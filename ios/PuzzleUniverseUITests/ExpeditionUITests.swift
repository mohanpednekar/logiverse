import XCTest

/// Expedition: the map opens from Explore, the ship's planet shows its sites, landing starts a
/// game, and coming back keeps the map until the player leaves it.
final class ExpeditionUITests: XCTestCase {
    @MainActor
    func testLandingOnAPlanetStartsItsFirstSite() throws {
        let app = XCUIApplication()
        app.launch()
        app.openTab("Explore")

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

        // A planet in an uncharted system shows what charts it and has no sites to land on.
        let far = app.buttons["expedition-planet-takuzu"]
        if far.waitForExistence(timeout: 3) && far.isHittable {
            far.tap()
            XCTAssertFalse(app.buttons["expedition-land"].exists, "no landing before the route is charted")
            sudoku.tap()
        }

        let land = app.buttons["expedition-land"]
        XCTAssertTrue(land.waitForExistence(timeout: 5))
        land.tap()
        XCTAssertTrue(app.descendants(matching: .any)["number-grid-cell-0"].waitForExistence(timeout: 30),
                      "landing opens the site's puzzle")
        app.goBack()

        // Back from the game, the map is still there; leaving it returns to the planets grid.
        let close = app.buttons["expedition-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
    }
}
