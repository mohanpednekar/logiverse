import XCTest

/// Walks every tab and its main pages, checking each fits the screen without scrolling at
/// the default text size, and attaches a screenshot of each. CI runs this on the smallest
/// and the largest iPhone it has, and keeps the screenshots as an artifact.
final class NavigationTourTests: XCTestCase {
    @MainActor
    func testEveryTabFitsOneScreen() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()

        // Today: all ten daily puzzles are visible at once.
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        for kind in allKinds { app.assertOnScreen(app.buttons["daily-\(kind)"], "daily \(kind)") }

        // A game takes the whole screen: no tab bar, board and number pad both visible.
        app.buttons["daily-sudoku"].tap()
        let lastCell = app.descendants(matching: .any)["number-grid-cell-80"]
        XCTAssertTrue(lastCell.waitForExistence(timeout: 30))
        let tabBar = app.tabBars.firstMatch
        XCTAssertFalse(tabBar.exists && tabBar.isHittable, "the tab bar hides during a game")
        let pad = app.buttons["number-pad-9"], undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(lastCell.isHittable && pad.isHittable && undo.isHittable)
        XCTAssertLessThanOrEqual(lastCell.frame.maxY, undo.frame.minY, "the board ends above the tools")
        attachScreenshot(app, "02-game-daily-sudoku")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Back on Today, now with a Continue card, everything still fits.
        app.assertOnScreen(app.buttons["today-continue"], "continue card")
        app.assertOnScreen(app.buttons["daily-sowing"], "last daily tile with a continue card")
        attachScreenshot(app, "01-today")

        // Worlds: the region with the most packs shows all of them at once.
        app.openPack("durer-engraving", region: "europe")
        XCTAssertTrue(app.buttons["pack-play-next"].waitForExistence(timeout: 5))
        let lastLevel = app.buttons["pack-level-12"]
        XCTAssertTrue(lastLevel.exists && lastLevel.isHittable, "the whole level grid fits the sheet")
        attachScreenshot(app, "04-pack-sheet")
        app.staticTexts["Dürer's Engraving"].firstMatch.swipeDown(velocity: .fast)
        for id in ["euler-officers", "durer-engraving", "cretan-labyrinth", "court-solitaire", "binary-lowlands"] {
            app.assertOnScreen(app.buttons["pack-\(id)"], "pack \(id)")
        }
        attachScreenshot(app, "03-worlds")

        // Explore: every planet at once, and the difficulty sheet fits its first size.
        app.openTab("Explore")
        for kind in allKinds { app.assertOnScreen(app.buttons["explore-\(kind)"], "explore \(kind)") }
        attachScreenshot(app, "05-explore")
        app.buttons["explore-futoshiki"].tap()
        let hard = app.buttons["new-game-hard"]
        XCTAssertTrue(hard.waitForExistence(timeout: 5) && hard.isHittable, "all three difficulties fit")
        attachScreenshot(app, "06-new-game")
        app.staticTexts["The Inequal Moons"].firstMatch.swipeDown(velocity: .fast)

        // Profile: totals and every planet tile; records and settings open on their own pages.
        app.openTab("Profile")
        for kind in allKinds { app.assertOnScreen(app.buttons["profile-kind-\(kind)"], "profile \(kind)") }
        attachScreenshot(app, "07-profile")
        app.buttons["profile-kind-sudoku"].tap()
        XCTAssertTrue(app.navigationBars["Sudoku"].waitForExistence(timeout: 5)
                      || app.navigationBars["Number Place"].exists)
        attachScreenshot(app, "08-planet-records")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["profile-settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        attachScreenshot(app, "09-settings")
    }
}
