import XCTest

final class TinyPuzzleUITests: XCTestCase {
    func testTinyPuzzleTapUndoAndResumeWithoutScrolling() {
        let app = XCUIApplication()
        app.launch()
        let latin = app.buttons["Latin Square"]
        XCTAssertTrue(latin.waitForExistence(timeout: 12))
        // The menu starts right under the title row, not halfway down an empty screen. Its first row is
        // Resume when an earlier test (or player) left a puzzle unfinished, so measure that row.
        let resumeRow = app.buttons["Resume"]
        let firstRow = resumeRow.exists ? resumeRow : latin
        XCTAssertLessThanOrEqual(firstRow.frame.minY / app.frame.height, 0.4, "first menu row \(firstRow.frame) in \(app.frame)")
        capture(app, named: "01-watch-menu")
        latin.tap()
        let startNew = app.buttons["Start new"]
        if startNew.waitForExistence(timeout: 2) { startNew.tap() }
        let cells = (0..<9).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(cells[0].waitForExistence(timeout: 10))
        assertBoardDominates(cells, in: app)
        capture(app, named: "02-tiny-latin-square")
        app.buttons["Puzzle rules"].tap()
        XCTAssertTrue(bar(app, "OK").waitForExistence(timeout: 5))
        assertRulesFit(app)
        capture(app, named: "06-latin-rules")
        bar(app, "OK").tap()
        guard let editable = cells.first(where: { $0.isEnabled && $0.isHittable && ($0.value as? String) == "Empty" }) else {
            XCTFail("No visible editable cell"); return
        }
        editable.tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        let undo = bar(app, "tiny-undo")
        XCTAssertEqual(undo.label, "Undo")
        undo.tap()
        XCTAssertEqual(undo.label, "Undo, adds 1 second")
        XCTAssertEqual(editable.value as? String, "Empty")
        editable.tap()
        app.swipeLeft()
        XCTAssertEqual(undo.label, "Undo, adds 2 seconds")
        XCTAssertEqual(editable.value as? String, "Empty", "Swipe left must undo without changing another cell")

        // The selected tile stays in place; rotating the physical Crown changes only that tile.
        let otherCells = cells.filter { $0.identifier != editable.identifier }
        let beforeCrown = otherCells.map { ($0.value as? String)?.components(separatedBy: ",").first }
        for _ in 0..<5 where editable.value as? String == "Empty" {
            XCUIDevice.shared.rotateDigitalCrown(delta: 0.1)
        }
        XCTAssertNotEqual(editable.value as? String, "Empty", "Crown must edit the selected tile")
        XCTAssertEqual(otherCells.map { ($0.value as? String)?.components(separatedBy: ",").first }, beforeCrown)
        capture(app, named: "05-watch-crown-selection")
        for _ in 0..<20 where editable.value as? String != "Empty" {
            bar(app, "tiny-undo").tap()
        }
        XCTAssertEqual(editable.value as? String, "Empty")
        editable.tap()
        app.swipeRight()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5), "Swipe right must return to the menu")
        XCTAssertTrue(app.buttons["Resume"].isHittable)
        XCTAssertTrue(app.buttons["Latin Square"].isHittable)
        XCTAssertTrue(app.buttons["Binary Puzzle"].isHittable)
        capture(app, named: "04-watch-resume-menu")
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        app.terminate()
        app.launch()
        app.buttons["Resume"].tap()
        XCTAssertTrue((editable.value as? String)?.hasPrefix("1") == true)
        bar(app, "Puzzle menu").tap()
        let binary = app.buttons["Binary Puzzle"]
        XCTAssertTrue(binary.waitForExistence(timeout: 10))
        binary.tap()
        XCTAssertTrue(startNew.waitForExistence(timeout: 5))
        capture(app, named: "07-replace-puzzle")
        startNew.tap()
        let binaryCells = (0..<16).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(binaryCells[15].waitForExistence(timeout: 10))
        assertBoardDominates(binaryCells, in: app)
        capture(app, named: "03-tiny-binary-puzzle")
        app.buttons["Puzzle rules"].tap()
        XCTAssertTrue(bar(app, "OK").waitForExistence(timeout: 5))
        assertRulesFit(app)
        capture(app, named: "08-binary-rules")
        bar(app, "OK").tap()

        bar(app, "Puzzle menu").tap()
        app.buttons["Latin Square"].tap()
        XCTAssertTrue(startNew.waitForExistence(timeout: 5))
        startNew.tap()
        let board = (0..<9).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(board[8].waitForExistence(timeout: 5))
        // Solve only from the visible given values, exactly as a player could.
        var grid = board.map { cell in
            Int((cell.value as? String)?.components(separatedBy: ",").first ?? "") ?? 0
        }
        XCTAssertTrue(solveLatin(&grid))
        for (index,cell) in board.enumerated() where cell.isEnabled {
            for _ in 0..<grid[index] { cell.tap() }
        }
        XCTAssertTrue(bar(app, "Next").waitForExistence(timeout: 8))
        capture(app, named: "09-solved")
    }

    /// Preserve a real local board through the fail-closed launch. The Debug
    /// argument can only lock the Watch, never enable a canonical build's practice.
    func testCanonicalLockHidesEveryWritableRouteAndPreservesLocalBoard() {
        let app = XCUIApplication()
        app.launch()
        let latin = app.buttons["Latin Square"]
        XCTAssertTrue(latin.waitForExistence(timeout: 12))
        latin.tap()
        let replace = app.buttons["Start new"]
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        let cells = (0..<9).map { app.buttons["tiny-cell-\($0)"] }
        XCTAssertTrue(cells[8].waitForExistence(timeout: 10))
        guard let edited = cells.first(where: { $0.isEnabled && $0.isHittable && ($0.value as? String) == "Empty" }) else {
            XCTFail("No visible editable Latin Square cell")
            return
        }
        edited.tap()
        let identifier = edited.identifier
        let previous = edited.value as? String
        XCTAssertTrue(previous?.hasPrefix("1") == true)
        app.terminate()

        app.launchArguments = ["-canonical-watch-lock"]
        app.launch()
        let locked = app.staticTexts["tiny-online-locked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 8))
        XCTAssertTrue(locked.isHittable)
        XCTAssertFalse(app.buttons["Resume"].exists)
        XCTAssertFalse(app.buttons["Latin Square"].exists)
        XCTAssertFalse(app.buttons["Binary Puzzle"].exists)
        XCTAssertFalse(app.buttons["Magic Square"].exists)
        XCTAssertFalse(app.buttons["Five Queens"].exists)
        XCTAssertFalse(app.buttons["tiny-undo"].exists)
        XCTAssertFalse(app.buttons[identifier].exists)
        app.swipeLeft()
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.2)
        XCTAssertTrue(locked.exists)
        capture(app, named: "14-canonical-watch-locked")
        app.terminate()

        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10))
        app.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons[identifier].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons[identifier].value as? String, previous)
        XCTAssertEqual(bar(app, "tiny-undo").label, "Undo")
    }

    func testMagicSquareAndFiveQueensFitTheWatch() {
        let app = XCUIApplication()
        app.launch()
        for (title, count, firstSymbol) in [("Magic Square", 9, "1"), ("Five Queens", 25, "Queen")] {
            let open = app.buttons[title]
            XCTAssertTrue(open.waitForExistence(timeout: 12), title)
            for _ in 0..<4 where !open.isHittable { app.swipeUp() }
            open.tap()
            let startNew = app.buttons["Start new"]
            if startNew.waitForExistence(timeout: 2) { startNew.tap() }
            let cells = (0..<count).map { app.buttons["tiny-cell-\($0)"] }
            XCTAssertTrue(cells[count - 1].waitForExistence(timeout: 10), title)
            assertBoardDominates(cells, in: app)
            capture(app, named: title == "Magic Square" ? "10-magic-square" : "11-five-queens")
            guard let editable = cells.first(where: { $0.isEnabled && $0.isHittable && ($0.value as? String) == "Empty" }) else {
                XCTFail("No visible editable cell on \(title)"); return
            }
            editable.tap()
            XCTAssertTrue((editable.value as? String)?.hasPrefix(firstSymbol) == true, title)
            bar(app, "tiny-undo").tap()
            XCTAssertEqual(editable.value as? String, "Empty", title)
            app.buttons["Puzzle rules"].tap()
            XCTAssertTrue(bar(app, "OK").waitForExistence(timeout: 5), title)
            assertRulesFit(app)
            capture(app, named: title == "Magic Square" ? "12-magic-rules" : "13-queens-rules")
            bar(app, "OK").tap()
            XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5), "Interruption must hide a started board")
            XCTAssertFalse(cells[0].exists)
            app.buttons["Resume"].tap()
            XCTAssertTrue(cells[0].waitForExistence(timeout: 5))
            XCTAssertEqual(bar(app, "tiny-undo").label, "Undo, adds 1 second")
            bar(app, "Puzzle menu").tap()
        }
    }

    /// watchOS can list a toolbar button more than once; use the copy on screen.
    private func bar(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", label, label))
        for index in 0..<matches.count where matches.element(boundBy: index).isHittable {
            return matches.element(boundBy: index)
        }
        return matches.firstMatch
    }

    private func solveLatin(_ grid: inout [Int]) -> Bool {
        guard let index = grid.firstIndex(of: 0) else { return true }
        let row = index / 3, column = index % 3
        for value in 1...3 where !(0..<3).contains(where: { grid[row * 3 + $0] == value || grid[$0 * 3 + column] == value }) {
            grid[index] = value
            if solveLatin(&grid) { return true }
            grid[index] = 0
        }
        return false
    }

    private func assertBoardDominates(_ cells: [XCUIElement], in app: XCUIApplication) {
        XCTAssertTrue(cells.allSatisfy { $0.exists && app.frame.contains($0.frame) })
        let board = cells.reduce(CGRect.null) { $0.union($1.frame) }
        XCTAssertGreaterThanOrEqual(board.width / app.frame.width, 0.75)
        XCTAssertGreaterThanOrEqual(board.height / app.frame.height, 0.55, "board \(board) in \(app.frame)")
        // Controls live in the row beside the clock, so the board starts just under it.
        XCTAssertLessThanOrEqual(board.minY / app.frame.height, 0.25, "board \(board) in \(app.frame)")
    }

    private func assertRulesFit(_ app: XCUIApplication) {
        for id in ["tiny-rules-description", "tiny-rules-edit", "tiny-rules-swipe"] {
            let element = app.descendants(matching: .any)[id]
            XCTAssertTrue(element.exists, id)
            XCTAssertTrue(app.frame.contains(element.frame), id + " must fit without scrolling")
        }
        XCTAssertTrue(bar(app, "OK").isHittable)
    }

    private func capture(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
