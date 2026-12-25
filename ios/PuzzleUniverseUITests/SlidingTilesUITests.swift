import XCTest

final class SlidingTilesUITests: XCTestCase {
    @MainActor
    func testSlidingTilesIsReachableOnlyInIsolatedDevFreePlay() {
        let app = XCUIApplication.onTestDay()
        app.launchArguments += ["-dev-mode", "-test-store", "-reset-test-store", "-sample-dailies", "0"]
        app.launch()
        // Dev save selection is intentionally persistent. Establish the
        // actual normal-save baseline through the visible dock, not AX value
        // assumptions or a reset of player progress.
        let dev = app.buttons["dev-mode-button"]
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        let toggle = app.switches["dev-save-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isHittable)
        if app.staticTexts["dev-save-active"].exists { toggle.flip() }
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        app.buttons["dev-panel-close"].tap()

        app.openTab("Atlas")
        let normalShelf = app.buttons["worlds-free-play"]
        XCTAssertTrue(normalShelf.waitForExistence(timeout: 10) && normalShelf.isHittable)
        XCTAssertTrue(normalShelf.label.contains("23"))
        normalShelf.tap()
        XCTAssertTrue(app.buttons["free-play-sudoku"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["free-play-slidingTiles"].exists)

        app.openTab("Atlas")
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isHittable)
        XCTAssertTrue(app.staticTexts["dev-save-normal"].exists)
        toggle.flip()
        XCTAssertTrue(app.staticTexts["dev-save-active"].waitForExistence(timeout: 10))
        app.buttons["dev-panel-close"].tap()
        app.openTab("Atlas")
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

        // Leave the real sandbox toggle off for the next test, and verify
        // that the internal-only puzzle vanishes from normal Free Play again.
        app.goBack()
        app.openTab("Atlas")
        XCTAssertTrue(dev.waitForExistence(timeout: 5) && dev.isHittable)
        dev.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isHittable)
        toggle.flip()
        XCTAssertTrue(app.staticTexts["dev-save-normal"].waitForExistence(timeout: 10))
        app.buttons["dev-panel-close"].tap()
        app.openTab("Atlas")
        XCTAssertTrue(normalShelf.waitForExistence(timeout: 10) && normalShelf.isHittable)
        XCTAssertTrue(normalShelf.label.contains("23"))
        normalShelf.tap()
        XCTAssertTrue(app.buttons["free-play-sudoku"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["free-play-slidingTiles"].exists)
    }
}
