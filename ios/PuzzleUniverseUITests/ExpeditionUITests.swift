import XCTest

/// Expedition: the map has its own tab, the ship's planet shows its sites, landing starts a
/// game, and coming back returns to the map.
final class ExpeditionUITests: XCTestCase {
    @MainActor
    func testLandingOnAPlanetStartsItsFirstSite() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-sample-expedition-mastery", "-test-store", "-reset-test-store"]
        app.launch()
        let bank = app.descendants(matching: .any)["token-bank"]
        XCTAssertTrue(bank.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10 of 10"), object: bank)], timeout: 10)
        app.openTab("Expedition")

        let sudoku = app.buttons["expedition-planet-sudoku"]
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10), "the first planet is on the map")
        XCTAssertFalse(app.buttons["expedition-panel-close"].exists, "the map opens without auto-selecting a planet")
        XCTAssertTrue((sudoku.value as? String ?? "").contains("suggested destination"))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: sudoku)], timeout: 5)
        XCTAssertTrue(sudoku.isHittable)
        sudoku.tap()
        XCTAssertTrue(app.buttons["expedition-site-1"].waitForExistence(timeout: 5), "the planet's sites show")
        XCTAssertFalse(app.buttons["expedition-site-2"].isEnabled, "sites open in order")
        attachScreenshot(app, "10-expedition")

        let land = app.buttons["expedition-land"]
        XCTAssertTrue(land.waitForExistence(timeout: 5))
        XCTAssertTrue(land.isHittable)
        XCTAssertTrue(land.label.contains("Land on site 1"))
        land.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30),
                      "landing opens the site's puzzle")
        app.dismissFirstRules()
        app.goBack()

        // Back from the game, the map and the tab bar are still there.
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabButton("Explore").waitForExistence(timeout: 5), "the tab bar comes back")
    }

    @MainActor
    func testUnmasteredExpeditionSiteExplainsPriorDifficulty() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-sample-expedition-fresh", "-test-store", "-reset-test-store"]
        app.launch()
        let bank = app.descendants(matching: .any)["token-bank"]
        XCTAssertTrue(bank.waitForExistence(timeout: 10))
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "10 of 10"), object: bank)], timeout: 10)
        app.openTab("Expedition")
        let sudoku = app.buttons["expedition-planet-sudoku"]
        XCTAssertTrue(sudoku.waitForExistence(timeout: 10))
        sudoku.tap()
        let site = app.buttons["expedition-site-1"]
        XCTAssertTrue(site.waitForExistence(timeout: 5))
        XCTAssertEqual(site.value as? String, "Clear Lunar first")
        let land = app.buttons["expedition-land"]
        XCTAssertTrue(land.waitForExistence(timeout: 5))
        XCTAssertTrue(land.isHittable)
        XCTAssertTrue(land.label.contains("Clear Lunar first"))
        land.tap()
        XCTAssertTrue(app.staticTexts["Clear Lunar for this puzzle first."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["number-grid-cell-0"].exists)
    }

    /// A planet past Lumen shows what it takes, opens the Eternity page, and buying it there (on
    /// the test store) takes the lock off.
    @MainActor
    func testALockedSystemOffersOdyssey() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-sample-expedition-fresh", "-test-store", "-reset-test-store"]
        app.launch()
        app.openTab("Expedition")

        // Zoomed right out with the panel closed, Vesper fits on the screen above Lumen.
        let panelClose = app.buttons["expedition-panel-close"]
        XCTAssertTrue(app.buttons["expedition-planet-sudoku"].waitForExistence(timeout: 10))
        XCTAssertFalse(panelClose.exists, "no panel opens automatically")
        for _ in 0..<4 { app.buttons["Zoom out"].tap() }
        let takuzu = app.buttons["expedition-planet-takuzu"]
        XCTAssertTrue(takuzu.waitForExistence(timeout: 10), "locked systems stay on the map")
        // A planet's state is its accessibility value; the label is only its name.
        let status = takuzu.value as? String ?? ""
        XCTAssertTrue(status.contains("In Eternity"), status)
        XCTAssertFalse(status.contains("In Odyssey"), status)
        takuzu.tap()

        let offer = app.buttons["expedition-odyssey"]
        XCTAssertTrue(offer.waitForExistence(timeout: 5), "a locked planet offers Eternity")
        XCTAssertFalse(app.buttons["expedition-land"].exists, "nothing to land on yet")
        attachScreenshot(app, "13-expedition-locked")
        offer.tap()

        let buy = app.buttons["odyssey-buy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "the Eternity page sells it")
        attachScreenshot(app, "14-odyssey")
        buy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["odyssey-active"].waitForExistence(timeout: 10), "Eternity is owned")
        app.closeSheet()

        // Owned, but the route still has to be charted from Lumen.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: offer)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed, "the offer goes once Eternity is owned")
        XCTAssertFalse(app.buttons["expedition-land"].exists, "Eternity doesn't skip the route")
    }
    @MainActor
    func testCompletedCosmosOpensNextAndKeepsOriginal() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-sample-expedition-complete", "-today", "2026-12-23"]
        app.launch()
        app.openTab("Expedition")
        let anomaly = app.buttons["journey-anomaly"]
        XCTAssertTrue(anomaly.waitForExistence(timeout: 10), "a completed original map reveals its optional destination")
        let next = app.buttons["expedition-next-cosmos"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        next.tap()
        XCTAssertTrue(app.staticTexts["expedition-cosmos-name"].waitForExistence(timeout: 10))
        let progress = app.descendants(matching: .any)["expedition-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "expedition-progress").count, 1)
        XCTAssertNotNil(progress.label.range(of: "^0 of [1-9][0-9]+ sites explored$", options: .regularExpression))
        XCTAssertTrue(app.staticTexts["Expedition"].exists, "the chapter changes only through earned milestones")
        XCTAssertFalse(next.exists)
        let history = app.buttons["expedition-cosmos-history"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        let original = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Original Cosmos")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        original.tap()
        wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "115 of 115 sites explored"), object: progress)], timeout: 5)
        XCTAssertFalse(next.exists, "a completed historic Cosmos cannot generate another")
        XCTAssertTrue(anomaly.waitForExistence(timeout: 5))
        app.openTab("Profile")
        let hall = app.buttons["profile-hall-of-fame"]
        for _ in 0..<5 where !hall.isHittable { app.swipeUp() }
        XCTAssertTrue(hall.waitForExistence(timeout: 5))
        XCTAssertTrue(hall.isHittable)
        hall.tap()
        XCTAssertTrue(app.navigationBars["Hall of Fame"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["hall-centerpiece"].waitForExistence(timeout: 5))
    }
    @MainActor
    func testHallOfFameIsAccessibleFromThePlayersSky() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-sample-expedition-complete", "-test-store", "-reset-test-store"]
        app.launch()
        app.openTab("Profile")
        let streak = app.buttons["profile-streak"]
        XCTAssertTrue(streak.waitForExistence(timeout: 10))
        XCTAssertTrue(streak.isHittable)
        streak.tap()
        let star = app.buttons["streak-star"]
        for _ in 0..<5 where !star.isHittable { app.swipeUp() }
        XCTAssertTrue(star.waitForExistence(timeout: 5))
        XCTAssertTrue(star.isHittable)
        star.tap()
        let hall = app.buttons["sky-hall-of-fame"]
        XCTAssertTrue(hall.waitForExistence(timeout: 10))
        XCTAssertTrue(hall.isHittable)
        hall.tap()
        XCTAssertTrue(app.navigationBars["Hall of Fame"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["hall-centerpiece"].waitForExistence(timeout: 5))
    }

}
