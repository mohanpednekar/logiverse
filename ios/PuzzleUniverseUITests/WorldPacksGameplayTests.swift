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
        assertBoardFits(app, cells: 9)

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
        assertBoardFits(app, cells: 25)
        for id in ["magic-row-total-0", "magic-row-total-4", "magic-column-total-4",
                   "magic-diagonal-total-0", "magic-diagonal-total-1"] {
            XCTAssertTrue(app.descendants(matching: .any)[id].exists, id)
        }

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Baghdad 5×5 with line totals"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testLatinSquareBoardFitsTheScreen() throws {
        let app = XCUIApplication()
        app.launch()
        let pack = app.buttons["pack-choi-squares"]
        for _ in 0..<6 where !(pack.exists && pack.isHittable) {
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
        assertBoardFits(app, cells: 25)
    }

    /// Every cell sits within the width of the tool bar (which spans the screen less its
    /// margins), above it, and centred on it.
    @MainActor
    private func assertBoardFits(_ app: XCUIApplication, cells count: Int,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let undo = app.buttons["game-tool-undo"], hint = app.buttons["game-tool-hint"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), file: file, line: line)
        // The simulator's window frame can be larger than the app's content, so measure
        // against the tool bar, which lays out with the board.
        let tools = undo.frame.union(hint.frame)
        let frames = (0..<count).map { app.descendants(matching: .any)["number-grid-cell-\($0)"].frame }
        let grid = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
        let margin: CGFloat = 13
        var problems: [String] = []
        if grid.minX < tools.minX - margin { problems.append("starts off the left edge") }
        if grid.maxX > tools.maxX + margin { problems.append("runs off the right edge") }
        if grid.maxY > tools.minY { problems.append("runs under the controls") }
        // Magic squares leave room for totals on the right, so allow that much off-centre.
        if abs(grid.midX - tools.midX) > grid.width * 0.25 { problems.append("isn't centred") }
        let cellFrames = frames.prefix(3).map { "\($0)" }.joined(separator: " ")
        XCTAssertTrue(problems.isEmpty,
                      "grid \(problems.joined(separator: ", ")): grid \(grid), tools \(tools), first cells \(cellFrames)",
                      file: file, line: line)
    }
}
