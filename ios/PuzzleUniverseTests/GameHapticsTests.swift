import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

/// Records the events the game asks for instead of vibrating.
@MainActor
final class RecordingHapticPlayer: HapticPlaying {
    private(set) var events: [HapticEvent] = []
    private var now: TimeInterval = 0

    func prepare() {}
    func play(_ event: HapticEvent, pattern: HapticPattern) { events.append(event) }

    /// A clock that moves a full second per action, so repeat limits never hide an event.
    func tick() -> TimeInterval {
        now += 1
        return now
    }

    func clear() { events.removeAll() }
}

final class GameHapticsTests: XCTestCase {
    @MainActor
    private func makeGame(_ route: GameRoute, suite: String) async throws -> (GameModel, ProgressStore, RecordingHapticPlayer) {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let store = ProgressStore(defaults: defaults)
        let recorder = RecordingHapticPlayer()
        let haptics = Haptics(player: recorder, isEnabled: { store.settings.haptics },
                              reduceMotion: { false }, clock: { recorder.tick() })
        let model = GameModel(route: route, store: store, haptics: haptics)
        await model.load()
        return (model, store, recorder)
    }

    @MainActor
    func testSudokuInteractionsEachHaveTheirOwnFeel() async throws {
        let day = DayKey(year: 2026, month: 3, day: 4)
        let (model, _, haptics) = try await makeGame(.daily(.sudoku, day), suite: "GameHaptics-sudoku")
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let n = puzzle.size

        // A cell whose row holds a given, so we can break the rule on purpose.
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { c in
            puzzle.givens[c] == nil && (0..<n).contains { puzzle.givens[(c / n) * n + $0] != nil }
        })
        let clash = try XCTUnwrap((0..<n).lazy.compactMap { puzzle.givens[(cell / n) * n + $0] }.first)

        model.tap(cell)
        model.toggleNoteMode()
        model.enter(puzzle.solution[cell])
        model.toggleNoteMode()
        model.enter(clash)
        model.erase()
        model.undo()
        model.erase()
        model.clearMistakes()
        XCTAssertEqual(haptics.events, [.select, .toggle, .mark, .toggle, .conflict, .clear, .undo, .clear, .checkClean])

        haptics.clear()
        model.hint()
        XCTAssertEqual(haptics.events, [.hint])

        // Finish the puzzle: the last move celebrates once and nothing else follows it.
        for c in 0..<puzzle.cellCount where model.session?.entries[c] == nil {
            model.tap(c)
            model.enter(puzzle.solution[c])
        }
        XCTAssertEqual(model.session?.completed, true)
        XCTAssertEqual(haptics.events.last, .solved, "a hinted solve sets no record")
        XCTAssertEqual(haptics.events.filter { $0.spec.tier == .celebration }.count, 1)
    }

    @MainActor
    func testFillingALineFeelsDifferentFromAPlainPlacement() async throws {
        let (model, _, haptics) = try await makeGame(.daily(.sudoku, DayKey(year: 2026, month: 3, day: 5)),
                                                     suite: "GameHaptics-line")
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let row = (0..<puzzle.size).filter { puzzle.givens[$0] == nil }
        XCTAssertGreaterThan(row.count, 1)
        for c in row {
            model.tap(c)
            model.enter(puzzle.solution[c])
        }
        XCTAssertEqual(Array(haptics.events.suffix(2)), [.select, .lineComplete])
    }

    @MainActor
    func testFirstCleanSolveIsAPersonalBest() async throws {
        let (model, _, haptics) = try await makeGame(.new(.futoshiki, .easy), suite: "GameHaptics-best")
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        for c in 0..<puzzle.cellCount where puzzle.givens[c] == nil {
            model.tap(c)
            model.enter(puzzle.solution[c])
        }
        XCTAssertEqual(haptics.events.last, .personalBest)
    }

    @MainActor
    func testNonogramDragPaintsAndCrossesAreMarks() async throws {
        let (model, _, haptics) = try await makeGame(.new(.nonogram, .easy), suite: "GameHaptics-nonogram")
        defer { model.stop() }
        model.paint(0, isFirst: true)
        model.paint(1, isFirst: false)
        model.endPaint()
        XCTAssertEqual(haptics.events.count, 2)
        XCTAssertTrue(haptics.events.allSatisfy { [.paint, .lineComplete, .conflict].contains($0) }, "\(haptics.events)")

        haptics.clear()
        model.setPaintMode(.cross)
        model.tap(2)
        XCTAssertEqual(haptics.events.first, .toggle)
        XCTAssertTrue([HapticEvent.mark, .lineComplete, .conflict].contains(haptics.events.last), "\(haptics.events)")
    }

    @MainActor
    func testTurningHapticsOffSilencesEverything() async throws {
        let (model, store, haptics) = try await makeGame(.new(.takuzu, .easy), suite: "GameHaptics-off")
        defer { model.stop() }
        store.settings.haptics = false
        let puzzle = try XCTUnwrap(model.puzzle)
        for c in 0..<puzzle.cellCount where puzzle.givens[c] == nil { model.tap(c) }
        model.undo()
        model.togglePause()
        XCTAssertEqual(haptics.events, [])
    }
}
