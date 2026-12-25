import XCTest
@testable import PuzzleCore

final class KeyboardPlayTests: XCTestCase {
    func testArrowsMoveAndStopAtTheEdges() {
        XCTAssertEqual(KeyboardMove.right.from(nil, size: 4), 0)
        XCTAssertEqual(KeyboardMove.right.from(0, size: 4), 1)
        XCTAssertEqual(KeyboardMove.down.from(1, size: 4), 5)
        XCTAssertEqual(KeyboardMove.left.from(4, size: 4), 4)
        XCTAssertEqual(KeyboardMove.up.from(2, size: 4), 2)
        XCTAssertEqual(KeyboardMove.down.from(14, size: 4), 14)
        XCTAssertEqual(KeyboardMove.right.from(99, size: 4), 0)
    }

    func testSmallGridsEnterEachDigitAtOnce() {
        var entry = DigitEntry(highest: 9)
        XCTAssertEqual(entry.type(1), [1])
        XCTAssertEqual(entry.type(9), [9])
        XCTAssertEqual(entry.type(0), [])
        XCTAssertNil(entry.finish())
    }

    func testLargerNumbersTakeTwoDigits() {
        var entry = DigitEntry(highest: 25)
        XCTAssertEqual(entry.type(1), [])
        XCTAssertEqual(entry.type(7), [17])
        XCTAssertEqual(entry.type(3), [3])
        XCTAssertEqual(entry.type(2), [])
        XCTAssertEqual(entry.type(9), [2, 9])
        XCTAssertEqual(entry.type(2), [])
        XCTAssertEqual(entry.finish(), 2)
        XCTAssertNil(entry.finish())
    }
}
