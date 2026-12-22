import XCTest

/// Walks every tab and its main pages and attaches a screenshot of each. Games and sheets must
/// fit the screen without scrolling at the default text size. The pack list on Worlds and the puzzle lists on
/// Today, Explore and Profile grow with every new type, so they scroll: each tile must be reachable and clear of
/// the tab bar. CI's iOS app build runs it on
/// one iPhone; the Screenshots workflow (on request) runs it on the smallest and largest.
final class NavigationTourTests: XCTestCase {
    @MainActor
    func testEveryTabFitsOneScreen() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()

        // Today: every daily puzzle can be reached.
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 10))
        for kind in allKinds { app.assertReachable(app.buttons["daily-\(kind)"], "daily \(kind)") }
        app.scrollToTop()

        // A game takes the whole screen: no tab bar, board and number pad both visible.
        app.buttons["daily-sudoku"].tap()
        let lastCell = app.descendants(matching: .any)["number-grid-cell-80"]
        XCTAssertTrue(lastCell.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        let worldsTab = app.tabButton("Worlds")
        XCTAssertFalse(worldsTab.exists && worldsTab.isHittable, "the tabs hide during a game")
        let pad = app.buttons["number-pad-9"], undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(lastCell.isHittable && pad.isHittable && undo.isHittable)
        XCTAssertLessThanOrEqual(lastCell.frame.maxY, undo.frame.minY, "the board ends above the tools")
        attachScreenshot(app, "02-game-daily-sudoku")
        app.goBack()

        // Back on Today, now with a Continue card, everything still fits.
        app.assertOnScreen(app.buttons["today-continue"], "continue card")
        app.assertReachable(app.buttons["daily-sowing"], "a later daily tile with a continue card")
        attachScreenshot(app, "01-today")

        // Worlds: one list of every pack, grouped by region. The first region's packs open the
        // screen; any pack opens its sheet with the whole level grid; the last pack scrolls into view.
        app.openTab("Worlds")
        app.scrollToTop()
        app.assertOnScreen(app.buttons["pack-grand-tour"], "the first pack")
        attachScreenshot(app, "03-worlds")
        app.openPack("durer-engraving")
        XCTAssertTrue(app.buttons["pack-play-next"].waitForExistence(timeout: 5))
        let lastLevel = app.buttons["pack-level-12"]
        XCTAssertTrue(lastLevel.exists && lastLevel.isHittable, "the whole level grid fits the sheet")
        attachScreenshot(app, "04-pack-sheet")
        app.closeSheet()
        app.assertReachable(app.buttons["pack-indiana-to-tokyo"], "the last pack")

        // Explore: every planet can be reached, and the difficulty sheet fits its first size.
        app.openTab("Explore")
        attachScreenshot(app, "05-explore")
        for kind in allKinds { app.assertReachable(app.buttons["explore-\(kind)"], "explore \(kind)") }
        app.scrollToTop()
        app.buttons["explore-futoshiki"].tap()
        let hard = app.buttons["new-game-hard"]
        XCTAssertTrue(hard.waitForExistence(timeout: 5) && hard.isHittable, "all three difficulties fit")
        attachScreenshot(app, "06-new-game")
        app.closeSheet()

        // Profile: totals and every planet tile; records and settings open on their own pages.
        app.openTab("Profile")
        attachScreenshot(app, "07-profile")
        for kind in allKinds { app.assertReachable(app.buttons["profile-kind-\(kind)"], "profile \(kind)") }
        app.scrollToTop()
        app.buttons["profile-kind-sudoku"].tap()
        XCTAssertTrue(app.staticTexts["Planet Nine"].waitForExistence(timeout: 5))
        attachScreenshot(app, "08-planet-records")
        app.goBack()
        app.buttons["profile-settings"].tap()
        XCTAssertTrue(app.switches["Haptic feedback"].waitForExistence(timeout: 5))
        attachScreenshot(app, "09-settings")

        // League: today's league puzzle opens with no Hint and no Check.
        app.openTab("League")
        app.assertReachable(app.buttons["league-play"], "league play")
        app.scrollToTop()
        attachScreenshot(app, "10-league")
        app.assertReachable(app.buttons["league-play"], "league play")
        app.buttons["league-play"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["league-game-label"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        XCTAssertFalse(app.buttons["game-tool-hint"].exists, "league games have no Hint")
        XCTAssertFalse(app.buttons["game-tool-check"].exists, "league games have no Check")
        attachScreenshot(app, "11-league-game")
        app.goBack()
        app.assertReachable(app.buttons["league-continue"], "continue the league try")
    }
}
