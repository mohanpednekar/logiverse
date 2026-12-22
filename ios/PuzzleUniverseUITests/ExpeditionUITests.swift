import XCTest

/// Expedition: the map opens from Explore, the ship's planet shows its sites, landing starts a
/// game, and coming back keeps the map until the player leaves it.
final class ExpeditionUITests: XCTestCase {
    @MainActor
    func testLandingOnAPlanetStartsItsFirstSite() throws {
        let app = XCUIApplication()
        app.launch()
        app.openTab("Explore")
        app.leaveExploreModes(keepMap: true)

        // A previous run may have left the map open; the Explore grid has the way in.
        let entry = app.buttons["explore-expedition"]
        if !app.buttons["expedition-close"].waitForExistence(timeout: 3) {
            XCTAssertTrue(entry.waitForExistence(timeout: 10), "Expedition entry on Explore")
            entry.tap()
        }

        let sudoku = app.buttons["expedition-planet-sudoku"]
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10), "the first planet is on the map")
        sudoku.tap()
        XCTAssertTrue(app.buttons["expedition-site-1"].waitForExistence(timeout: 5), "the planet's sites show")
        XCTAssertFalse(app.buttons["expedition-site-2"].isEnabled, "sites open in order")
        attachScreenshot(app, "10-expedition")

        let land = app.buttons["expedition-land"]
        XCTAssertTrue(land.waitForExistence(timeout: 5))
        land.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30),
                      "landing opens the site's puzzle")
        app.dismissFirstRules()
        app.goBack()

        // Back from the game, the map is still there; leaving it returns to the planets grid.
        let close = app.buttons["expedition-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
    }

    /// A planet past Lumen shows what it takes, opens the Odyssey page, and buying it there (on
    /// the test store) takes the lock off.
    @MainActor
    func testALockedSystemOffersOdyssey() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-test-store", "-reset-test-store"]
        app.launch()
        app.openTab("Explore")
        app.leaveExploreModes(keepMap: true)
        let entry = app.buttons["explore-expedition"]
        if !app.buttons["expedition-close"].waitForExistence(timeout: 3) {
            XCTAssertTrue(entry.waitForExistence(timeout: 10), "Expedition entry on Explore")
            entry.tap()
        }

        // Zoomed right out with the panel closed, Vesper fits on the screen above Lumen.
        let panelClose = app.buttons["expedition-panel-close"]
        XCTAssertTrue(panelClose.waitForExistence(timeout: 10))
        panelClose.tap()
        for _ in 0..<4 { app.buttons["Zoom out"].tap() }
        let takuzu = app.buttons["expedition-planet-takuzu"]
        XCTAssertTrue(takuzu.waitForExistence(timeout: 10), "locked systems stay on the map")
        takuzu.tap()

        let offer = app.buttons["expedition-odyssey"]
        XCTAssertTrue(offer.waitForExistence(timeout: 5), "a locked planet offers Odyssey")
        XCTAssertFalse(app.buttons["expedition-land"].exists, "nothing to land on yet")
        attachScreenshot(app, "13-expedition-locked")
        offer.tap()

        let buy = app.buttons["odyssey-buy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "the Odyssey page sells it")
        attachScreenshot(app, "14-odyssey")
        buy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["odyssey-active"].waitForExistence(timeout: 10), "Odyssey is owned")
        app.closeSheet()

        // Owned, but the route still has to be charted from Lumen.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: offer)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed, "the offer goes once Odyssey is owned")
        XCTAssertFalse(app.buttons["expedition-land"].exists, "Odyssey doesn't skip the route")
        app.buttons["expedition-close"].tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
    }
}
