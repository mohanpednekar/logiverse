import XCTest
@testable import PuzzleCore

/// Player-facing names follow docs/puzzle-clearance.md.
final class NamingTests: XCTestCase {
    func testSudokuIsNumberPlaceInJapanOnly() {
        XCTAssertEqual(PuzzleKind.sudoku.displayName(regionCode: "JP"), "Number Place")
        XCTAssertEqual(PuzzleKind.sudoku.displayName(regionCode: "jp"), "Number Place")
        for region in ["US", "IN", "GB", "DE", nil] as [String?] {
            XCTAssertEqual(PuzzleKind.sudoku.displayName(regionCode: region), "Sudoku")
        }
    }

    func testOtherNamesDoNotDependOnRegion() {
        for kind in PuzzleKind.allCases where kind != .sudoku && kind != .jigsawSudoku {
            XCTAssertEqual(kind.displayName(regionCode: "JP"), kind.displayName(regionCode: "US"))
        }
        XCTAssertEqual(PuzzleKind.takuzu.displayName(regionCode: "FR"), "Binary Puzzle")
    }

    func testRegionCodeFromLocaleIdentifier() {
        XCTAssertEqual(PuzzleKind.regionCode(fromLocaleIdentifier: "ja_JP"), "JP")
        XCTAssertEqual(PuzzleKind.regionCode(fromLocaleIdentifier: "en_JP@calendar=japanese"), "JP")
        XCTAssertEqual(PuzzleKind.regionCode(fromLocaleIdentifier: "en-IN"), "IN")
        XCTAssertEqual(PuzzleKind.regionCode(fromLocaleIdentifier: "zh_Hant_TW"), "TW")
        XCTAssertNil(PuzzleKind.regionCode(fromLocaleIdentifier: "ja"))
        XCTAssertNil(PuzzleKind.regionCode(fromLocaleIdentifier: "en"))
    }
}
