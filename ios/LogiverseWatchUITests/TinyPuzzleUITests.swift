import XCTest

final class TinyPuzzleUITests: XCTestCase {
    func testTinyPuzzleTapUndoAndResumeWithoutScrolling() {
        let app = XCUIApplication()
        app.launch()
        let latin = app.buttons["Latin Square"]
        XCTAssertTrue(latin.waitForExistence(timeout: 12))
        capture(app, named: "01-watch-menu")
        latin.tap()
        let startNew = app.buttons["Start new"]
        if startNew.waitForExistence(timeout: 2) { startNew.tap() }
        let cells = (0..<9).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(cells[0].waitForExistence(timeout: 10))
        XCTAssertTrue(cells.allSatisfy { $0.exists && $0.frame.intersects(app.frame) })
        capture(app, named: "02-tiny-latin-square")
        guard let editable = cells.first(where: { $0.isEnabled && $0.isHittable && ($0.value as? String) == "Empty" }) else {
            XCTFail("No visible editable cell"); return
        }
        editable.tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.buttons["Undo"].tap()
        XCTAssertEqual(editable.value as? String, "Empty")
        editable.tap()
        app.swipeLeft()
        XCTAssertEqual(editable.value as? String, "Empty", "Swipe left must undo without changing another cell")
        editable.tap()
        app.swipeRight()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5), "Swipe right must return to the menu")
        capture(app, named: "04-watch-resume-menu")
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.terminate()
        app.launch()
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.buttons["Puzzle menu"].tap()
        let binary = app.buttons["Binary Puzzle"]
        XCTAssertTrue(binary.waitForExistence(timeout: 10))
        binary.tap()
        if startNew.waitForExistence(timeout: 2) { startNew.tap() }
        let binaryCells = (0..<16).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(binaryCells[15].waitForExistence(timeout: 10))
        XCTAssertTrue(binaryCells.allSatisfy { $0.exists && $0.frame.intersects(app.frame) })
        capture(app, named: "03-tiny-binary-puzzle")
    }

    private func capture(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
