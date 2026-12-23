import XCTest

final class WorldPacksGameplayTests: XCTestCase {
    @MainActor
    func testOpeningAPackStartsItsFirstMagicSquare() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-sample-world-mastery", "-test-store", "-reset-test-store"]
        app.launch()

        // Open the pack the way a player does: Worlds tab, scroll to the pack.
        app.openPack("lo-shu")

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
        app.dismissFirstRules()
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
        app.launchArguments += ["-sample-world-mastery", "-test-store", "-reset-test-store"]
        app.launch()

        // Open the pack the way a player does: Worlds tab, scroll to the pack.
        app.openPack("baghdad-squares")
        let play = app.buttons["pack-play-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()

        let cells = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "number-grid-cell-"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 30))
        app.dismissFirstRules()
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
        app.launchArguments += ["-sample-world-mastery", "-test-store", "-reset-test-store"]
        app.launch()
        // Open the pack the way a player does: Worlds tab, scroll to the pack.
        app.openPack("choi-squares")
        let play = app.buttons["pack-play-next"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        let cells = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "number-grid-cell-"))
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 30))
        app.dismissFirstRules()
        assertBoardFits(app, cells: 25)
    }

    @MainActor
    func testCompletedCollectionShowsFreshOneAndKeepsArchive() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-sample-world-complete", "-test-store", "-reset-test-store"]
        app.launch()
        app.openPack("lo-shu")
        let progress = app.descendants(matching: .any)["pack-collection-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertTrue(progress.label.contains("0 of 12"))
        let menu = app.buttons["pack-collection-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertTrue(menu.label.contains("Collection 2"))
        XCTAssertFalse(app.buttons["pack-level-2"].isEnabled)
        XCTAssertFalse(app.buttons["pack-buy"].exists)
        menu.tap()
        let original = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Collection 1 · Complete")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5) && original.isHittable)
        original.tap()
        XCTAssertTrue(app.buttons["pack-level-12"].isEnabled)
        let replay = app.buttons["pack-level-1"]
        XCTAssertTrue(replay.isHittable)
        replay.tap()
        XCTAssertTrue(app.descendants(matching: .any)["magic-total"].waitForExistence(timeout: 20))
        app.dismissFirstRules()
        app.goBack()
        app.openPack("lo-shu")
        XCTAssertTrue(app.buttons["pack-collection-menu"].label.contains("Collection 2"))
        let start = app.buttons["pack-play-next"]
        XCTAssertTrue(start.isHittable)
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["magic-total"].waitForExistence(timeout: 20))
    }

    /// Every cell sits within the width of the bottom tools, Undo to Notes (which span the
    /// screen less its margins), above them, and centred on them.
    @MainActor
    private func assertBoardFits(_ app: XCUIApplication, cells count: Int,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let undo = app.buttons["game-tool-undo"], notes = app.buttons["game-tool-notes"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), file: file, line: line)
        // The simulator's window frame can be larger than the app's content, so measure
        // against the tool bar, which lays out with the board.
        let tools = undo.frame.union(notes.frame)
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
