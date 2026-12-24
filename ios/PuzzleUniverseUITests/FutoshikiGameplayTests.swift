import XCTest

final class FutoshikiGameplayTests: XCTestCase {
    @MainActor
    func testDailyFutoshikiExposesInequalitiesAndSupportsNotesUndo() throws {
        // On the test day, whose daily set includes Futoshiki.
        let app = XCUIApplication.onTestDay()
        app.launch()

        // Navigate exactly as a player does; no save injection or hidden controls.
        let daily = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Daily Futoshiki")).firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: 10))
        XCTAssertTrue(daily.isHittable)
        daily.tap()

        let cellQuery = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "number-grid-cell-"))
        let first = cellQuery.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        app.dismissFirstRules()
        let cells = cellQuery.allElementsBoundByIndex
        let labels = cells.map(\.label)
        // Both endpoints of the actual generated clues must be reachable in the
        // accessibility tree, not hidden in the decorative chevron graphics.
        XCTAssertTrue(labels.contains { $0.contains("less than row ") })
        XCTAssertTrue(labels.contains { $0.contains("greater than row ") })

        // Select a visible empty board cell, add a pencil note, and undo it
        // using the same tools as a player would.
        let cell = try XCTUnwrap(cells.first(where: { $0.isHittable && $0.label.contains(", empty") }))
        let id = cell.identifier
        let initialLabel = cell.label
        cell.tap()
        let notes = app.buttons["game-tool-notes"]
        XCTAssertTrue(notes.isHittable)
        notes.tap()
        let one = app.buttons["number-pad-1"]
        XCTAssertTrue(one.isHittable)
        XCTAssertEqual(one.label, "Note 1")
        one.tap()

        let selectedCell = app.descendants(matching: .any).matching(identifier: id).firstMatch
        let noted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", ", notes 1"), object: selectedCell)
        XCTAssertEqual(XCTWaiter.wait(for: [noted], timeout: 5), .completed)

        let undo = app.buttons["game-tool-undo"]
        XCTAssertTrue(undo.isHittable)
        XCTAssertTrue(undo.isEnabled)
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", initialLabel), object: selectedCell)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)

        // A note is no earlier move, so undoing it never adds time.
        XCTAssertEqual(undo.label, "Undo")
        one.tap()
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertEqual(undo.label, "Undo")

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Daily Futoshiki after notes and undo"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
