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
        let app = XCUIApplication.onTestDay()
        app.launch()

        // Today: the day's five Lunar dailies, and only those, can be reached; Solar waits.
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 10))
        for kind in testDayKinds { app.assertReachable(app.buttons["daily-\(kind)"], "daily \(kind)") }
        for kind in allKinds where !testDayKinds.contains(kind) {
            XCTAssertFalse(app.buttons["daily-\(kind)"].exists, "daily \(kind) is not in the day's set")
        }
        app.assertReachable(app.descendants(matching: .any)["daily-locked-easy"], "locked Solar tier")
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
        app.assertReachable(app.buttons["daily-loneNumbers"], "the last daily tile with a continue card")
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
        app.leaveExploreModes()
        attachScreenshot(app, "05-explore")
        for kind in allKinds { app.assertReachable(app.buttons["explore-\(kind)"], "explore \(kind)") }
        app.scrollToTop()
        app.buttons["explore-futoshiki"].tap()
        let hard = app.buttons["new-game-hard"]
        XCTAssertTrue(hard.waitForExistence(timeout: 5) && hard.isHittable, "the free tiers, Beginner to Hard, fit")
        XCTAssertTrue(app.buttons["new-game-beginner"].isHittable, "Beginner tops the list")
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

        // League, from the top of Explore: today's league puzzle opens with no Hint and no Check.
        app.openTab("Explore")
        app.scrollToTop()
        app.assertReachable(app.buttons["explore-league"], "league entry")
        app.buttons["explore-league"].tap()
        app.assertReachable(app.buttons["league-play"], "league play")
        app.scrollToTop()
        attachScreenshot(app, "12-league")
        app.assertReachable(app.buttons["league-play"], "league play")
        app.buttons["league-play"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["league-game-label"].waitForExistence(timeout: 30))
        app.dismissFirstRules()
        XCTAssertFalse(app.buttons["game-tool-hint"].exists, "league games have no Hint")
        XCTAssertFalse(app.buttons["game-tool-check"].exists, "league games have no Check")
        // The board stays hidden, with no clock, until Start.
        let start = app.buttons["league-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "a league try waits for Start")
        attachScreenshot(app, "13-league-start")
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5), "Start shows the board")
        attachScreenshot(app, "14-league-game")
        app.goBack()
        app.assertReachable(app.buttons["league-continue"], "continue the league try")
        app.scrollToTop()
        app.buttons["league-close"].tap()
        XCTAssertTrue(app.buttons["explore-league"].waitForExistence(timeout: 5), "back to Explore's planets")

        // Archive: by date opens a day's dailies; by puzzle lists every day of one type.
        app.openTab("Archive")
        // The chosen view is remembered between launches, so pick By date rather than assume it.
        let byDate = app.segmentedControls["archive-browse"].buttons["By date"]
        XCTAssertTrue(byDate.waitForExistence(timeout: 5))
        byDate.tap()
        // The app runs on the test day, so that is the newest day in the archive.
        let todayKey = testDay
        let todayRow = app.buttons["archive-\(todayKey)"]
        XCTAssertTrue(todayRow.waitForExistence(timeout: 5), "today is the newest day in the archive")
        attachScreenshot(app, "10-archive-by-date")
        todayRow.tap()
        XCTAssertTrue(app.buttons["daily-sudoku"].waitForExistence(timeout: 5), "a day lists its ladder")
        app.goBack()
        app.segmentedControls["archive-browse"].buttons["By puzzle"].tap()
        for kind in allKinds { app.assertReachable(app.buttons["archive-kind-\(kind)"], "archive \(kind)") }
        app.scrollToTop()
        app.buttons["archive-kind-futoshiki"].tap()
        XCTAssertTrue(app.buttons["archive-futoshiki-\(todayKey)"].waitForExistence(timeout: 5),
                      "a puzzle lists every archive day")
        attachScreenshot(app, "11-archive-by-puzzle")
    }
}
