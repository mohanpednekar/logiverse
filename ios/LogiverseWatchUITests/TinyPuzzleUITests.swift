import XCTest

final class TinyPuzzleUITests: XCTestCase {
    func testTinyPuzzleTapUndoAndResumeWithoutScrolling() {
        let app = XCUIApplication()
        app.launch()
        let latin = app.buttons["Latin Square"]
        XCTAssertTrue(latin.waitForExistence(timeout: 12))
        latin.tap()
        let startNew = app.buttons["Start new"]
        if startNew.waitForExistence(timeout: 2) { startNew.tap() }
        let cells = (0..<9).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(cells[0].waitForExistence(timeout: 10))
        XCTAssertTrue(cells.allSatisfy { $0.exists && $0.frame.intersects(app.frame) })
        guard let editable = cells.first(where: { $0.isEnabled && $0.isHittable && ($0.value as? String) == "Empty" }) else {
            XCTFail("No visible editable cell"); return
        }
        editable.tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.buttons["Undo"].tap()
        XCTAssertEqual(editable.value as? String, "Empty")
        editable.tap()
        app.buttons["Puzzle menu"].tap()
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.terminate()
        app.launch()
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
    }
}
