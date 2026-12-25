import XCTest

final class SlidingTilesUITests: XCTestCase {
    @MainActor
    func testSlidingTilesIsReachableOnlyInIsolatedDevFreePlay() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-dev-mode", "-test-store", "-reset-test-store", "-sample-dailies", "0"]
        app.launch()
        app.openTab("Worlds") // stable route identifier, even when tab displays Explore
        XCTAssertTrue(app.buttons["worlds-free-play"].label.contains("23"))
        app.buttons["worlds-free-play"].tap()
        XCTAssertTrue(app.buttons["free-play-sudoku"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["free-play-slidingTiles"].exists)
        app.openTab("Worlds")
        let dev = app.buttons["dev-mode-button"]
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        let toggle = app.switches["dev-save-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isHittable)
        if toggle.value as? String == "0" { toggle.tap() }
        let active = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        wait(for: [active], timeout: 10)
        app.buttons["Done"].tap()
        app.openTab("Worlds")
        let shelf = app.buttons["worlds-free-play"]
        XCTAssertTrue(shelf.waitForExistence(timeout: 10) && shelf.isHittable)
        XCTAssertTrue(shelf.label.contains("24"))
        shelf.tap()
        let tiles = app.buttons["free-play-slidingTiles"]
        app.assertReachable(tiles, "Internal Sliding Tiles")
        tiles.tap()
        let lunar = app.buttons["new-game-beginner"]
        XCTAssertTrue(lunar.waitForExistence(timeout: 5) && lunar.isHittable)
        lunar.tap()
        XCTAssertTrue(app.buttons["sliding-tile-0"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let board = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sliding-tile-"))
        XCTAssertEqual(board.count, 9)
        let before = board.allElementsBoundByIndex.map(\.label)
        let tile = board.matching(NSPredicate(format: "enabled == true")).firstMatch
        XCTAssertTrue(tile.exists && tile.isHittable)
        tile.tap()
        XCTAssertNotEqual(board.allElementsBoundByIndex.map(\.label), before)
        let undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5) && undo.isHittable)
        undo.tap()
        XCTAssertEqual(board.allElementsBoundByIndex.map(\.label), before)
    }
}
