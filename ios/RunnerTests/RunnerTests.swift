import PDFKit
import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {

  func testSyntheticTurkishStatementAmounts() {
    XCTAssertEqual(StatementReader.cents("1.234,56"), 123456)
    XCTAssertEqual(StatementReader.cents("1234,56"), 123456)
    XCTAssertEqual(StatementReader.cents("-1.234,56"), -123456)
    XCTAssertNil(StatementReader.cents("12.34,56"))
    XCTAssertNil(StatementReader.cents("-1234,56+"))
    XCTAssertNil(StatementReader.cents("1.234,56 USD"))
  }

  func testSyntheticTurkishStatementDates() {
    XCTAssertEqual(StatementReader.isoDate("29 Şubat 2024"), "2024-02-29")
    XCTAssertNil(StatementReader.isoDate("29 Şubat 2025"))
    XCTAssertNil(StatementReader.isoDate("31 Nisan 2026"))
  }


  private func sample(_ debt: String) throws -> PDFDocument {
    let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 600, height: 760))
    let data = renderer.pdfData { context in
      context.beginPage()
      func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, right: Bool = false) {
        let font = UIFont.systemFont(ofSize: 9)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let width = (text as NSString).size(withAttributes: attrs).width
        (text as NSString).draw(at: CGPoint(x: right ? x - width : x, y: y), withAttributes: attrs)
      }
      draw("GARANTI", 30, 20)
      draw("Kart Numarası **** 9999", 30, 40)
      draw("Hesap Kesim Tarihi 10 Ocak 2026", 30, 60)
      draw("Son Ödeme Tarihi 20 Ocak 2026", 30, 80)
      draw("Dönem Borcunuz " + debt, 30, 100)
      draw("İşlem Tarihi", 30, 140)
      draw("Kalan Borç / Taksit", 300, 140)
      draw("Bonus (TL)", 445, 140, right: true)
      draw("Tutar (TL)", 555, 140, right: true)
      draw("ÖNCEKİ DÖNEMDEN DEVİR EDİLEN TUTAR", 110, 160)
      draw("900,00", 555, 160, right: true)
      draw("01 Ocak 2026 TEST", 30, 180)
      draw("25,00x2=50,00 1.Taksit", 300, 180)
      draw("1,25", 445, 180, right: true)
      draw("25,00", 555, 180, right: true)
      draw("02 Ocak 2026 BONUS", 30, 200)
      draw("5,00-", 445, 200, right: true)
      draw("03 Ocak 2026 TEST", 30, 220)
      draw("25,00+", 555, 220, right: true)
      draw("04 Ocak 2026 SHOP", 30, 240)
      draw("2,00 USD", 465, 240)
      draw("75,50", 555, 240, right: true)
      draw("DÖNEM FAİZİ", 110, 260)
      draw("4,50", 555, 260, right: true)
      draw("Toplam", 30, 280)
      draw(debt, 555, 280, right: true)
    }
    return try XCTUnwrap(PDFDocument(data: data))
  }

  func testGarantiColumns() throws {
    for positioned in [true, false] {
      let parsed = try StatementReader.read(sample("980,00"), preferPositioned: positioned)
      let rows = try XCTUnwrap(parsed["entries"] as? [[String: Any]])
      XCTAssertEqual(rows.compactMap { $0["cents"] as? Int }, [90000, 2500, -2500, 7550, 450])
      XCTAssertEqual(rows.compactMap { $0["kind"] as? String }, ["carried", "purchase", "refund", "purchase", "interest"])
      XCTAssertEqual(rows.compactMap { $0["installmentOf"] as? Int }, [2])
      XCTAssertEqual(rows.compactMap { $0["foreign"] as? String }, ["2,00 USD"])
    }
  }

  func testMismatchIsNotBalancedArtificially() throws {
    let parsed = try StatementReader.read(sample("981,00"))
    let rows = try XCTUnwrap(parsed["entries"] as? [[String: Any]])
    XCTAssertNotEqual(rows.compactMap { $0["cents"] as? Int }.reduce(0, +), parsed["debt"] as? Int)
  }

  func testLabelledIssuerPDFRoutesToTablePreview() throws {
    for bank in ["Akbank Axess", "Türkiye İş Bankası Maximum", "Yapı Kredi World", "QNB Finansbank"] {
      let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 600, height: 760))
      let lines = [bank, "Kart No: 1111 **** **** 1234", "Hesap Kesim Tarihi: 14.12.2026",
                   "Son Ödeme Tarihi: 24.12.2026", "Dönem Borcu: 250,00 TL",
                   "İşlem Tarihi Açıklama Tutar (TL)", "02.12.2026 Test Market 250,00", "Toplam 250,00"]
      let data = renderer.pdfData { context in
        context.beginPage()
        for (i, line) in lines.enumerated() {
          (line as NSString).draw(at: CGPoint(x: 24, y: CGFloat(i * 24 + 24)),
              withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
        }
      }
      let document = try XCTUnwrap(PDFDocument(data: data))
      let payload = try StatementReader.read(document)
      XCTAssertEqual(payload["tableRows"] as? [String], lines)
      XCTAssertNil(payload["entries"])
    }
  }
}
