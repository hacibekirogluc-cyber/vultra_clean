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

}
