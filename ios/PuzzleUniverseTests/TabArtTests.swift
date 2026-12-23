import SwiftUI
import XCTest
@testable import PuzzleUniverse

final class TabArtTests: XCTestCase {
    /// Every tab but Today, which shows the current level's body, has a drawing that stays on its board.
    func testEveryTabHasItsOwnDrawing() {
        let board = CGRect(x: 0, y: 0, width: TabArt.board, height: TabArt.board).insetBy(dx: -0.5, dy: -0.5)
        for tab in AppTab.allCases {
            guard let art = tab.art else {
                XCTAssertEqual(tab, .today)
                continue
            }
            XCTAssertFalse(art.layers.isEmpty, tab.title)
            for (index, layer) in art.layers.enumerated() {
                XCTAssertFalse(layer.path.isEmpty, "\(tab.title), layer \(index)")
                XCTAssertFalse(layer.colors.isEmpty, "\(tab.title), layer \(index)")
                XCTAssertTrue(board.contains(layer.path.boundingRect), "\(tab.title), layer \(index): \(layer.path.boundingRect)")
            }
        }
    }

    func testTraceReadsEveryStep() {
        var expected = Path()
        expected.move(to: CGPoint(x: 1, y: 2.5))
        expected.addLine(to: CGPoint(x: -3, y: 4))
        expected.addCurve(to: CGPoint(x: 9, y: 10), control1: CGPoint(x: 5, y: 6), control2: CGPoint(x: 7, y: 8))
        expected.closeSubpath()
        XCTAssertEqual(TabArt.trace("M1 2.5 L-3 4 C5 6 7 8 9 10 Z"), expected)
    }

    /// The system files Logiverse under games and offers it Game Mode.
    func testTheAppIsRegisteredAsAGame() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertEqual(info["LSApplicationCategoryType"] as? String, "public.app-category.puzzle-games")
        XCTAssertEqual(info["LSSupportsGameMode"] as? Bool, true)
        XCTAssertEqual(info["GCSupportsGameMode"] as? Bool, true)
    }
}
