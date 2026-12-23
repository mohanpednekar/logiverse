import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

/// Hints point the way in two taps and never solve anything; competitive rounds have none.
final class GameHintTests: XCTestCase {
    @MainActor
    private func makeStore(_ suite: String) throws -> ProgressStore {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return ProgressStore(defaults: defaults)
    }

    @MainActor
    func testAHintOpensInTwoStepsAndNeverFillsACell() async throws {
        let recorder = RecordingHapticPlayer()
        let haptics = Haptics(player: recorder, reduceMotion: { false }, clock: { recorder.tick() })
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 6, day: 2)),
                              store: try makeStore("GameHint-steps"), haptics: haptics)
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let before = try XCTUnwrap(model.session?.entries)
        XCTAssertTrue(model.hintsAllowed)
        XCTAssertTrue(model.hintAvailable)

        model.hint()
        let look = try XCTUnwrap(model.shownHint)
        XCTAssertEqual(look.depth, .look)
        XCTAssertEqual(model.hintText, look.hint.look)
        XCTAssertEqual(model.hintCells, Set(look.hint.area))
        XCTAssertTrue(model.hintCanOpenFurther)
        XCTAssertTrue(model.clockRunning, "opening a hint starts the clock like any move")

        model.hint()
        XCTAssertEqual(model.shownHint?.depth, .rule)
        XCTAssertEqual(model.hintText, look.hint.rule)
        XCTAssertEqual(model.hintCells, Set(look.hint.focus))
        XCTAssertFalse(model.hintCanOpenFurther)
        XCTAssertFalse(model.hintAvailable, "a fully open hint has nothing more to sell")

        model.hint()
        XCTAssertEqual(model.session?.hintsUsed, 2, "a fully open hint doesn't count again")
        XCTAssertEqual(recorder.events, [.hint, .hint])
        XCTAssertEqual(model.session?.entries, before, "hints never fill a cell")

        // Playing the step the hint pointed at puts the hint away.
        let cell = try XCTUnwrap(look.hint.focus.first)
        model.tap(cell)
        model.enter(puzzle.solution[cell])
        XCTAssertNil(model.shownHint)
        XCTAssertNil(model.hintText)
        XCTAssertTrue(model.hintAvailable)

        // The next hint starts again from where to look, and Close puts it away.
        model.hint()
        XCTAssertEqual(model.shownHint?.depth, .look)
        model.dismissHint()
        XCTAssertNil(model.shownHint)
    }

    @MainActor
    func testMoveHintsDoNotMakeTheMove() async throws {
        let model = GameModel(route: .new(.pegSolitaire, .easy), store: try makeStore("GameHint-peg"))
        await model.load()
        defer { model.stop() }
        model.hint()
        model.hint()
        XCTAssertEqual(model.session?.movesMade, 0)
        XCTAssertEqual(model.shownHint?.hint.step, .clearPeg)
    }

    @MainActor
    func testCompetitiveRoundsHaveNoHints() async throws {
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 6, day: 3)),
                              store: try makeStore("GameHint-competitive"),
                              clockStart: .countdown(seconds: 1), sleep: { _ in })
        await model.load()
        defer { model.stop() }
        await model.countdownTask?.value
        XCTAssertFalse(model.isLocked)
        XCTAssertFalse(model.hintsAllowed)
        model.hint()
        XCTAssertNil(model.shownHint)
        XCTAssertEqual(model.session?.hintsUsed, 0)
    }
}
