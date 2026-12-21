import Foundation
import AppKit
import PDFKit

// Standalone synthetic macOS PDFKit smoke test; no Firebase, Flutter app,
// paid service, user data or network operation. Not an iOS simulator test.
@main
struct AppleStatementPreview {
    static func main() throws {
        let body = NSFont.systemFont(ofSize: 16, weight: .regular)
        let display = NSFont.systemFont(ofSize: 40, weight: .semibold)
        print("macOS system text font: \(body.fontName)")
        print("macOS system display font: \(display.fontName)")
        precondition(StatementReader.cents("1.234,56") == 123456)
        precondition(StatementReader.cents("1234,56") == 123456)
        precondition(StatementReader.cents("-1.234,56") == -123456)
        precondition(StatementReader.cents("12.34,56") == nil)
        precondition(StatementReader.cents("-1234,56+") == nil)
        precondition(StatementReader.cents("1.234,56 USD") == nil)
        precondition(StatementReader.isoDate("29 Şubat 2024") == "2024-02-29")
        precondition(StatementReader.isoDate("29 Şubat 2025") == nil)
        precondition(StatementReader.isoDate("31 Nisan 2026") == nil)
        do {
            _ = try StatementReader.read(PDFDocument())
            fatalError("Empty PDF must be rejected")
        } catch StatementReader.Failure.noText {
            print("Empty PDF rejected as unreadable text")
        }
        print("Synthetic macOS PDFKit smoke tests passed.")
    }
}
