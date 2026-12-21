import XCTest

final class WorldPacksGameplayTests: XCTestCase {
    @MainActor
    func testOpeningAPackStartsItsFirstMagicSquare() throws {
        let app = XCUIApplication()
        app.launch()

        // Scroll down to the packs the way a player would.
        let pack = app.buttons["pack-lo-shu"]
        for _ in 0..<6 where !(pack.exists && pack.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(pack.waitForExistence(timeout: 10))
        XCTAssertTrue(pack.isHittable)
        pack.tap()

        // The sheet tells the puzzle's story and opens level 1; later levels stay locked.
        XCTAssertTrue(app.staticTexts["The Lo Shu Turtle"].waitForExistence(timeout: 5))
        let locked = app.buttons["pack-level-2"]
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        XCTAssertFalse(locked.isEnabled)
        let play = app.buttons["pack-play-next"]
        XCTAssertTrue(play.isHittable)
        play.tap()

        XCTAssertTrue(app.descendants(matching: .any)["magic-total"].waitForExistence(timeout: 20))
        let cells = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "number-grid-cell-"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(cells.count, 9, "the first Lo Shu level is a 3×3 square")
        XCTAssertTrue(app.buttons["number-pad-9"].exists)
        XCTAssertFalse(app.buttons["number-pad-10"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Lo Shu level 1"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testFiveByFiveSquareShowsRunningLineTotals() throws {
        let app = XCUIApplication()
        app.launch()

        let pack = app.buttons["pack-baghdad-squares"]
        for _ in 0..<8 where !(pack.exists && pack.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(pack.waitForExistence(timeout: 10))
        pack.tap()
        let play = app.buttons["pack-play-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()

        let cells = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "number-grid-cell-"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(cells.count, 25, "Baghdad squares are 5×5")
        XCTAssertTrue(app.buttons["number-pad-25"].exists)
        for id in ["magic-row-total-0", "magic-row-total-4", "magic-column-total-4",
                   "magic-diagonal-total-0", "magic-diagonal-total-1"] {
            XCTAssertTrue(app.descendants(matching: .any)[id].exists, id)
        }

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Baghdad 5×5 with line totals"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
