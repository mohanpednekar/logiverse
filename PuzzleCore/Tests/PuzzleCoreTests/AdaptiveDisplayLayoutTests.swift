import XCTest
@testable import PuzzleCore

final class AdaptiveDisplayLayoutTests: XCTestCase {
    func testCoverInnerAndTabletUseCurrentWindowGeometry() {
        XCTAssertFalse(AdaptiveDisplayLayout.usesSideBySide(width: 466, height: 678))
        XCTAssertTrue(AdaptiveDisplayLayout.usesSideBySide(width: 890, height: 626))
        XCTAssertTrue(AdaptiveDisplayLayout.usesSideBySide(width: 1133, height: 744))
        XCTAssertFalse(AdaptiveDisplayLayout.usesSideBySide(width: 626, height: 890))
        XCTAssertFalse(AdaptiveDisplayLayout.usesSideBySide(width: 700, height: 744))
        XCTAssertFalse(AdaptiveDisplayLayout.usesSideBySide(width: 890, height: 626, accessibility: true))
    }

    func testFoldGutterRemainsAtWindowMidpointWithTrailingRail() {
        let width: Double = 770 // 890 minus 80pt rail and 40pt page margins
        let panes = AdaptiveDisplayLayout.paneWidths(width: width, rail: 80)
        XCTAssertEqual(20 + panes.leading + 12, 445, accuracy: 0.01)
        XCTAssertEqual(panes.leading + panes.trailing + 24, width, accuracy: 0.01)
    }

    func testLeadingRailAndSmallProposalNeverProduceNegativeWidths() {
        let panes = AdaptiveDisplayLayout.paneWidths(width: 900, rail: 80, railOnLeading: true)
        XCTAssertEqual(80 + 20 + panes.leading + 12, (900 + 80 + 40) / 2, accuracy: 0.01)
        let small = AdaptiveDisplayLayout.paneWidths(width: 10, rail: 80)
        XCTAssertEqual(small.leading, 0)
        XCTAssertEqual(small.trailing, 0)
    }

    func testNumericPadsKeepAllSymbolsAndOrderedReflow() {
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 9, wide: false, height: 678), 9)
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 9, wide: true, height: 500), 3)
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 16, wide: true, height: 500), 4)
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 25, wide: true, height: 500), 5)
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 25, wide: true, height: 250), 9)
        XCTAssertEqual(AdaptiveDisplayLayout.numberColumns(symbols: 4, wide: true, height: 250), 4)
    }
}
