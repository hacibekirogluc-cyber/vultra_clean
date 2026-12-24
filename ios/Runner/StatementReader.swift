import Foundation
import PDFKit

// Kredi kartı ekstresi okuyucu.
//
// PDF yalnızca telefonda okunur; hiçbir yere gönderilmez ve kopyası saklanmaz.
// PDFKit'in düz metni sütunları karıştırdığı için satırlar, yazı parçalarının
// sayfadaki konumundan yeniden kurulur. Tutarlar kuruş (Int) olarak tutulur.
// Sonuç JSON olarak Flutter'a verilir (lib/statement.dart).

enum StatementReader {
    enum Failure: String, Error { case unreadable, noText, unknownBank }

    private struct Cell { let text: String; let left: CGFloat; let right: CGFloat }
    private struct Row {
        let y: CGFloat
        var cells: [Cell]
        var text: String { cells.map(\.text).joined(separator: " ") }
    }

    // MARK: - Giriş

    static func read(_ document: PDFDocument, preferPositioned: Bool = false) throws -> [String: Any] {
        var pages: [[Row]] = []
        for i in 0..<document.pageCount {
            if let page = document.page(at: i) { pages.append(rows(of: page)) }
        }
        let all = pages.flatMap { $0 }
        guard !all.isEmpty else { throw Failure.noText }
        // Route explicit issuer headers before scanning for Garanti references
        // in merchant descriptions. Never send raw PDF data off device.
        let issuer = #"^(?:AKBANK|QNB|(?:TURKIYE )?IS BANKASI|YAPI (?:VE )?KREDI)(?: |$)"#
        let hasIssuer = all.prefix(12).contains { match(issuer, fold($0.text)) != nil }
        if hasIssuer {
            guard pages.count == 1, document.pageCount == 1, all.count <= 4000, all.allSatisfy({ $0.text.count <= 500 }) else {
                throw Failure.unreadable
            }
            return ["tableRows": all.map(\.text)]
        }
        guard all.contains(where: { fold($0.text).contains("GARANTI") }) else { throw Failure.unknownBank }
        let standard = garanti(all)
        if !preferPositioned, let result = standard, reconciles(result) { return result }

        // PDFKit can join several columns into one selection. Re-read using
        // independent glyph geometry, never adding rows to the first pass.
        // Word selections retain spaces and composed Turkish characters even
        // when PDFKit reports overlapping character boxes for a whole word.
        var words: [Row] = []
        for index in 0..<document.pageCount {
            if let page = document.page(at: index) {
                words.append(contentsOf: wordRows(page))
            }
        }
        let byWord = garanti(words, headers: all)
        if let result = byWord, reconciles(result) { return result }
        var precise: [Row] = []
        for index in 0..<document.pageCount {
            if let page = document.page(at: index) {
                precise.append(contentsOf: positionedRows(page))
            }
        }
        let alternate = garanti(precise, headers: all)
        if let result = alternate, reconciles(result) { return result }
        // Preserve the mismatch so the Flutter import gate blocks the save.
        guard let result = (preferPositioned ? (byWord ?? alternate) : (standard ?? byWord ?? alternate)) else { throw Failure.unknownBank }
        return result
    }

    private static func reconciles(_ statement: [String: Any]) -> Bool {
        guard let debt = statement["debt"] as? Int,
              let entries = statement["entries"] as? [[String: Any]] else { return false }
        var total = 0
        for entry in entries {
            guard let amount = entry["cents"] as? Int else { return false }
            let (next, overflow) = total.addingReportingOverflow(amount)
            if overflow { return false }
            total = next
        }
        return total == debt
    }

    private static func wordRows(_ page: PDFPage) -> [Row] {
        guard let string = page.string, string.utf16.count <= 100_000,
              let token = try? NSRegularExpression(pattern: #"\S+"#) else { return [] }
        let source = string as NSString
        let range = NSRange(location: 0, length: source.length)
        var cells: [(y: CGFloat, cell: Cell)] = []
        for item in token.matches(in: string, range: range) {
            let text = source.substring(with: item.range).precomposedStringWithCanonicalMapping
            guard text != "bosluk", NSMaxRange(item.range) <= page.numberOfCharacters,
                  let selection = page.selection(for: item.range) else { continue }
            let box = selection.bounds(for: page)
            guard !box.isEmpty, !box.isInfinite else { continue }
            cells.append((box.midY, Cell(text: text, left: box.minX, right: box.maxX)))
        }
        return grouped(cells)
    }

    // Keep account metadata from the first pass when re-reading columns.
    private static func positionedRows(_ page: PDFPage) -> [Row] {
        guard let string = page.string else { return [] }
        let source = string as NSString
        guard source.length == page.numberOfCharacters, source.length <= 100_000 else { return [] }
        var glyphs: [(y: CGFloat, cell: Cell)] = []
        for index in 0..<source.length {
            let rect = page.characterBounds(at: index)
            guard !rect.isEmpty, !rect.isInfinite else { continue }
            let character = source.substring(with: NSRange(location: index, length: 1))
            if character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            glyphs.append((rect.midY, Cell(text: character, left: rect.minX, right: rect.maxX)))
        }
        return grouped(glyphs).compactMap { line in
            var cells: [Cell] = []
            for glyph in line.cells {
                if let last = cells.last, glyph.left - last.right < 5 {
                    let space = glyph.left - last.right > 1.1 ? " " : ""
                    cells[cells.count - 1] = Cell(text: last.text + space + glyph.text,
                        left: last.left, right: max(last.right, glyph.right))
                } else {
                    cells.append(glyph)
                }
            }
            cells.removeAll { $0.text == "bosluk" }
            return cells.isEmpty ? nil : Row(y: line.y, cells: cells)
        }
    }

    // MARK: - Garanti BBVA

    private static let headPatterns: [(String, String)] = [
        ("card", #"^Kart Numarası (.*\d{4})"#),
        ("limit", #"^Kart Limiti ([\d.,]+)"#),
        ("cut", #"^Hesap Kesim Tarihi (\d+ \S+ \d{4})"#),
        ("due", #"^Son Ödeme Tarihi (\d+ \S+ \d{4})"#),
        ("debt", #"^Dönem Borcunuz (-?[\d.,]+[+-]?)"#),
        ("minimum", #"^Min\. Ödeme Tutarı ([\d.,]+)"#),
        ("rate", #"^Aylık güncel faiz oranları: Akdi faiz: %([\d,]+)"#),
        ("available", #"kullanılabilir limitiniz ([\d.,]+)"#),
    ]

    private static func garanti(_ rows: [Row], headers: [Row] = []) -> [String: Any]? {
        var head: [String: String] = [:]
        var entries: [[String: Any]] = []
        var section = "", card = ""
        var amountRight: CGFloat = 0, installmentLeft: CGFloat = 0
        var inTable = false

        for row in headers + rows {
            let text = row.text
            for (key, pattern) in headPatterns where head[key] == nil {
                if let m = match(pattern, text) { head[key] = m[1] }
            }
        }
        for row in rows {
            let text = row.text
            if text.contains("İşlem Tarihi"), text.contains("Tutar"), let last = row.cells.last {
                inTable = true
                amountRight = last.right
                installmentLeft = row.cells.first { $0.text.hasPrefix("Kalan") }?.left ?? amountRight - 250
                card = head["card"].map { String($0.suffix(4)) } ?? ""
                continue
            }
            guard inTable, let first = row.cells.first, let last = row.cells.last else { continue }
            if first.text == "Toplam" || text.hasPrefix("Toplam ") { inTable = false; continue }
            if let m = match(#"SANAL KART.*(\d{4})$"#, text) { card = m[1]; continue }
            // The Bonus column and the original foreign amount are not TL charges.
            guard let value = cents(last.text), abs(last.right - amountRight) < 10 else {
                // Tutarsız satır: işyeri grubu başlığı ("Süpermarket" gibi).
                if match(#"^\d{2} \S+ \d{4}"#, text) == nil, text.count < 110 { section = text }
                continue
            }

            let middle = row.cells.dropLast()
            var title = middle.filter { $0.left < installmentLeft - 2 }.map(\.text).joined(separator: " ")
            let rest = middle.filter { $0.left >= installmentLeft - 2 }.map(\.text).joined(separator: " ")
            var entry: [String: Any] = ["section": section, "card": card]
            if let m = match(#"^(\d{2} \S+ \d{4})\s+(.*)$"#, title), let iso = isoDate(m[1]) {
                entry["date"] = iso
                title = m[2]
            }
            if let m = match(#"([\d.]+,\d{2})x(\d+)=[\d.,]+\s+(\d+)\.Taksit"#, rest),
               let each = cents(m[1]), let of = Int(m[2]), let no = Int(m[3]) {
                entry["installmentEach"] = each
                entry["installmentOf"] = of
                entry["installmentNo"] = no
            }
            if let m = match(#"([\d.]+,\d{2} (USD|EUR|GBP))"#, rest) { entry["foreign"] = m[1] }

            guard !title.isEmpty else { continue }
            let credit = last.text.hasSuffix("+") || value < 0
            entry["title"] = title
            entry["cents"] = credit ? -abs(value) : value
            entry["kind"] = kind(fold(title), credit: credit)
            entries.append(entry)
        }

        guard let debtText = head["debt"], let debt = signedCents(debtText),
              let due = head["due"].flatMap(isoDate), let cut = head["cut"].flatMap(isoDate),
              due >= cut, let cardNumber = head["card"],
              String(cardNumber.suffix(4)).allSatisfy({ $0.isASCII && $0.isNumber }),
              !entries.isEmpty else { return nil }

        var out: [String: Any] = ["bank": "Garanti BBVA", "debt": debt, "due": due, "cut": cut, "entries": entries]
        out["last4"] = String(cardNumber.suffix(4))
        for key in ["limit", "minimum", "available"] {
            if let v = head[key].flatMap(signedCents) { out[key] = v }
        }
        if let v = head["rate"].flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) }) { out["rate"] = v }
        return out
    }

    private static func kind(_ title: String, credit: Bool) -> String {
        if title.contains("DEVIR EDILEN") { return "carried" }
        if title.contains("ODEMENIZ ICIN") { return "payment" }
        if title.contains("ODULDUZELTME") { return "adjustment" }
        if credit { return "refund" }
        if match(#"\b(FAIZ|KKDF|BSMV)"#, title) != nil { return "interest" }
        if match(#"KART (UYELIK )?(UCRETI|AIDATI)|YILLIK (KART|UYELIK)"#, title) != nil { return "fee" }
        if match(#"NAKIT (AVANS|CEKIM)"#, title) != nil { return "cash" }
        return "purchase"
    }

    // MARK: - Sayfa düzeni

    /// Aynı hizadaki yazı parçalarını soldan sağa tek satırda toplar.
    private static func rows(of page: PDFPage) -> [Row] {
        let length = ((page.string ?? "") as NSString).length
        guard length > 0, let all = page.selection(for: NSRange(location: 0, length: length)) else { return [] }
        var cells: [(y: CGFloat, cell: Cell)] = []
        for line in all.selectionsByLine() {
            let text = (line.string ?? "").precomposedStringWithCanonicalMapping
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || text == "bosluk" { continue } // görünmez dolgu metni
            let b = line.bounds(for: page)
            cells.append((b.midY, Cell(text: text, left: b.minX, right: b.maxX)))
        }
        return grouped(cells)
    }

    private static func grouped(_ fragments: [(y: CGFloat, cell: Cell)]) -> [Row] {
        let cells = fragments.sorted { $0.y > $1.y }
        var out: [Row] = []
        for (y, cell) in cells {
            if let last = out.last, abs(last.y - y) < 2.5 {
                out[out.count - 1].cells.append(cell)
            } else {
                out.append(Row(y: y, cells: [cell]))
            }
        }
        return out.map { Row(y: $0.y, cells: $0.cells.sorted { $0.left < $1.left }) }
    }

    // MARK: - Yardımcılar

    private static let months = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz",
                                 "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

    static func isoDate(_ text: String) -> String? {
        let p = text.split(separator: " ").map(String.init)
        guard p.count == 3, let d = Int(p[0]), let y = Int(p[2]),
              let m = months.firstIndex(where: { fold($0) == fold(p[1]) }) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = DateComponents(year: y, month: m + 1, day: d)
        guard (1900...9999).contains(y), let date = calendar.date(from: parts) else { return nil }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == y, actual.month == m + 1, actual.day == d else { return nil }
        return String(format: "%04d-%02d-%02d", y, m + 1, d)
    }

    /// "1.234,56", "1.234,56+" ya da "-1.234,56" → kuruş. Tutar değilse nil.
    static func cents(_ text: String) -> Int? {
        guard match(#"^-?([0-9]+|[0-9]{1,3}(\.[0-9]{3})+),[0-9]{2}[+-]?$"#, text) != nil,
              !(text.hasPrefix("-") && (text.hasSuffix("+") || text.hasSuffix("-"))),
              let v = Int(text.filter(\.isNumber)) else { return nil }
        return (text.hasPrefix("-") || text.hasSuffix("-")) ? -v : v
    }

    private static func signedCents(_ text: String) -> Int? {
        guard let amount = cents(text) else { return nil }
        return text.hasSuffix("+") ? -abs(amount) : amount
    }

    /// Büyük harf ve aksansız ("Süpermarket" → "SUPERMARKET").
    private static func fold(_ s: String) -> String {
        s.uppercased(with: Locale(identifier: "tr_TR"))
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "İ", with: "I")
    }

    private static var cache: [String: NSRegularExpression] = [:]

    private static func match(_ pattern: String, _ text: String) -> [String]? {
        guard let rx = cache[pattern] ?? (try? NSRegularExpression(pattern: pattern)) else { return nil }
        cache[pattern] = rx
        guard let m = rx.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
    }
}

#if canImport(UIKit)
import Flutter
import UIKit
import UniformTypeIdentifiers

/// "vultra/statement" kanalı: PDF seçtirir, gerekirse şifreyle açar, okur.
final class StatementChannel: NSObject, UIDocumentPickerDelegate {
    static let shared = StatementChannel()

    private var pending: FlutterResult?
    /// Şifre beklenirken bellekte duran belge; okununca bırakılır.
    private var document: PDFDocument?

    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "vultra/statement", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            switch call.method {
            case "pick":
                self.pick(result)
            case "unlock":
                let password = (call.arguments as? [String: Any])?["password"] as? String ?? ""
                self.unlock(password, result)
            case "discard":
                self.document = nil
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func pick(_ result: @escaping FlutterResult) {
        guard pending == nil, let top = topController() else {
            result(["status": "cancelled"])
            return
        }
        document = nil
        pending = result
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        top.present(picker, animated: true)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(["status": "cancelled"])
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return finish(["status": "cancelled"]) }
        let data = try? Data(contentsOf: url)
        try? FileManager.default.removeItem(at: url) // seçicinin geçici kopyası
        guard let data = data, let pdf = PDFDocument(data: data) else {
            return finish(["status": StatementReader.Failure.unreadable.rawValue])
        }
        if pdf.isLocked {
            document = pdf
            return finish(["status": "locked"])
        }
        parse(pdf) { self.finish($0) }
    }

    private func unlock(_ password: String, _ result: @escaping FlutterResult) {
        guard let pdf = document else { return result(["status": "cancelled"]) }
        guard pdf.unlock(withPassword: password) else { return result(["status": "locked"]) }
        document = nil
        parse(pdf) { result($0) }
    }

    private let parserQueue = DispatchQueue(label: "vultra.statement.parser", qos: .userInitiated)

    private func parse(_ pdf: PDFDocument, _ done: @escaping ([String: Any]) -> Void) {
        parserQueue.async {
            let out: [String: Any]
            do {
                let json = try JSONSerialization.data(withJSONObject: StatementReader.read(pdf))
                out = ["status": "ok", "json": String(decoding: json, as: UTF8.self)]
            } catch {
                let failure = (error as? StatementReader.Failure) ?? .unreadable
                out = ["status": failure.rawValue]
            }
            DispatchQueue.main.async { done(out) }
        }
    }

    private func finish(_ value: [String: Any]) {
        pending?(value)
        pending = nil
    }

    private func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
#endif
