import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

/// When the clock starts: solo games on the player's move, never by themselves; multiplayer
/// after a countdown (the one exception, for live rounds).
final class ClockStartTests: XCTestCase {
    @MainActor
    private func makeStore(_ suite: String) throws -> ProgressStore {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return ProgressStore(defaults: defaults)
    }

    @MainActor
    func testWeeklyBoardLocksOnUTCExpiryEvenWithoutLeavingGame() async throws {
        let suite = "ClockStart-weekly-expiry"
        let store = try makeStore(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let week = LeagueWeek(containing: DayKey(year: 2027, month: 2, day: 8))
        let end = CanonicalCalendar.globalLeague.boundary(of: week.next.monday)
        var clock = end.addingTimeInterval(-2)
        var state = LeagueState()
        state.devUseWeeklyLeagues(today: week.monday, playerKey: 7)
        var snapshot = SaveData()
        snapshot.league = state
        defaults.set(try JSONEncoder().encode(snapshot), forKey: ProgressStore.devSaveKey)
        store.switchSave(to: ProgressStore.devSaveKey)
        store.now = { clock }
        let ledger = try XCTUnwrap(state.weeklyLedger)
        let entry = try XCTUnwrap(state.weeklyEntry)
        let attempt = try XCTUnwrap(ledger.preview(ledger.announced[0], at: clock.timeIntervalSince1970, entry: entry))
        let model = GameModel(route: .league(.init(scored: .init(weekly: attempt))), store: store)
        await model.load()
        defer { model.stop() }
        model.startLeagueTry()
        XCTAssertFalse(model.leagueAwaitingStart)
        let cell = try XCTUnwrap(attempt.puzzle.givens.firstIndex(where: { $0 == nil }))
        let before = try XCTUnwrap(model.session)
        let solvedBefore = store.stats(for: attempt.puzzle.kind).solved
        let wallet = store.tokensNow.earned
        clock = end
        XCTAssertTrue(model.isLocked)
        model.tap(cell)
        model.enter(attempt.puzzle.solution[cell])
        model.secondPassed()
        XCTAssertTrue(model.weeklyAttemptExpired)
        XCTAssertFalse(model.clockRunning)
        XCTAssertEqual(model.session?.entries, before.entries)
        XCTAssertFalse(model.solveForDev())
        XCTAssertFalse(model.showCompletion)
        XCTAssertEqual(store.stats(for: attempt.puzzle.kind).solved, solvedBefore)
        XCTAssertEqual(store.tokensNow.earned, wallet)
        XCTAssertNil(store.savedSession(id: attempt.puzzle.id))
        XCTAssertFalse(store.league.weeklyLedger?.played ?? true)
    }

    @MainActor
    func testSoloClockWaitsForTheFirstMove() async throws {
        let store = try makeStore("ClockStart-solo")
        let recorder = RecordingHapticPlayer()
        let haptics = Haptics(player: recorder, reduceMotion: { false }, clock: { recorder.tick() })
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 6)), store: store, haptics: haptics)
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        XCTAssertEqual(model.clockStart, .solo)
        XCTAssertNil(model.countdown, "solo games have no countdown")
        XCTAssertFalse(model.clockRunning)

        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        model.tap(cell)
        XCTAssertFalse(model.clockRunning, "choosing a cell isn't a move")
        model.enter(puzzle.solution[cell])
        XCTAssertTrue(model.clockRunning, "the first entry starts the clock")
        XCTAssertFalse(recorder.events.contains(.countdownTick))

        // A restart is a fresh start: the clock waits again.
        model.restart()
        XCTAssertFalse(model.clockRunning)
    }

    @MainActor
    func testAPencilNoteCountsAsTheFirstMove() async throws {
        let store = try makeStore("ClockStart-note")
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 7)), store: store)
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        model.tap(cell)
        model.toggleNoteMode()
        model.enter(1)
        XCTAssertTrue(model.clockRunning)
    }

    @MainActor
    func testEverySoloModeWaitsForTheFirstMove() async throws {
        let day = DayKey(year: 2026, month: 5, day: 12)
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first)
        let routes: [GameRoute] = [
            .new(.futoshiki, .easy), .daily(.sudoku, day), .daily(.takuzu, day.offset(by: -3)),
            .pack(PackLevelRef(packID: pack.id, index: 0)),
            .expedition(PackLevelRef(packID: Expedition.packID(for: .sudoku), index: 0)),
        ]
        for (i, route) in routes.enumerated() {
            let model = GameModel(route: route, store: try makeStore("ClockStart-mode-\(i)"))
            await model.load()
            XCTAssertNotNil(model.puzzle, "\(route) loads")
            XCTAssertFalse(model.clockRunning, "\(route) waits for the first move")
            model.secondPassed()
            XCTAssertEqual(model.session?.elapsed, 0, "\(route) counts no time before a move")
            model.stop()
        }
    }

    @MainActor
    func testAnExpeditionHasNoClockEvenAfterMoves() async throws {
        let ref = PackLevelRef(packID: Expedition.packID(for: .sudoku), index: 0)
        let model = GameModel(route: .expedition(ref), store: try makeStore("ClockStart-expedition"))
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        model.tap(cell)
        model.enter(puzzle.solution[cell])
        XCTAssertFalse(model.clockRunning)
        model.togglePause()
        XCTAssertFalse(model.isPaused)
    }

    @MainActor
    func testAReopenedGameOpensPausedUntilResume() async throws {
        let suite = "ClockStart-resume"
        let store = try makeStore(suite)
        let first = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 8)), store: store)
        await first.load()
        let puzzle = try XCTUnwrap(first.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        first.tap(cell)
        first.enter(puzzle.solution[cell])
        first.stop()

        let saved = try XCTUnwrap(store.savedSession(id: puzzle.id))
        let resumed = GameModel(route: .resume(saved.puzzle.id), store: store)
        await resumed.load()
        defer { resumed.stop() }
        XCTAssertTrue(resumed.isPaused, "a reopened game opens paused, its board hidden")
        XCTAssertTrue(resumed.isLocked)
        let elapsed = try XCTUnwrap(resumed.session?.elapsed)
        resumed.secondPassed()
        XCTAssertEqual(resumed.session?.elapsed, elapsed, "no time counts until Resume")
        resumed.togglePause()
        resumed.secondPassed()
        XCTAssertEqual(resumed.session?.elapsed, elapsed + 1, "Resume carries the clock on")
    }

    @MainActor
    func testAPausedGameStaysPausedUntilResume() async throws {
        let store = try makeStore("ClockStart-pause")
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 13)), store: store)
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let open = (0..<puzzle.cellCount).filter { puzzle.givens[$0] == nil }
        model.tap(open[0])
        model.enter(puzzle.solution[open[0]])
        XCTAssertTrue(model.clockRunning)

        // Coming back from the background, an ad or How to play leaves the game paused; only the
        // player's Resume (or the hint or Check they paid an ad for) carries the clock on.
        model.togglePause()
        let elapsed = try XCTUnwrap(model.session?.elapsed)
        model.secondPassed()
        model.tap(open[1])
        model.enter(puzzle.solution[open[1]])
        XCTAssertEqual(model.session?.elapsed, elapsed, "a paused game neither counts nor takes moves")
        XCTAssertNil(model.session?.entries[open[1]] ?? nil)
        model.togglePause()
        model.secondPassed()
        XCTAssertEqual(model.session?.elapsed, elapsed + 1)
    }

    @MainActor
    func testMultiplayerCountsDownWithTicksThenGoes() async throws {
        let store = try makeStore("ClockStart-multiplayer")
        let recorder = RecordingHapticPlayer()
        let haptics = Haptics(player: recorder, reduceMotion: { false }, clock: { recorder.tick() })
        // Seconds pass instantly here; the game itself waits a real second per tick.
        let model = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 9)), store: store,
                              haptics: haptics, clockStart: .countdown(seconds: 3), sleep: { _ in })
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })

        // Before the countdown finishes the board is locked, and nothing waits on a move.
        XCTAssertEqual(model.countdown, 3)
        XCTAssertTrue(model.isLocked)
        model.tap(cell)
        model.enter(puzzle.solution[cell])
        XCTAssertNil(model.session?.entries[cell] ?? nil, "input is ignored during the countdown")

        await model.countdownTask?.value
        XCTAssertNil(model.countdown)
        XCTAssertFalse(model.isLocked)
        XCTAssertTrue(model.clockRunning, "the clock runs after go, without waiting for a move")
        XCTAssertEqual(recorder.events, [.countdownTick, .countdownTick, .countdownTick, .countdownGo])
    }

    @MainActor
    func testOnlyMultiplayerClocksTickEachSecond() async throws {
        let recorder = RecordingHapticPlayer()
        let haptics = Haptics(player: recorder, reduceMotion: { false }, clock: { recorder.tick() })

        let solo = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 10)),
                             store: try makeStore("ClockStart-solo-tick"), haptics: haptics)
        await solo.load()
        defer { solo.stop() }
        let puzzle = try XCTUnwrap(solo.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        solo.secondPassed()
        XCTAssertEqual(solo.session?.elapsed, 0, "no time passes before the first move")
        solo.tap(cell)
        solo.enter(puzzle.solution[cell])
        recorder.clear()
        solo.secondPassed()
        XCTAssertEqual(solo.session?.elapsed, 1)
        XCTAssertEqual(recorder.ticks, 1, "a running solo clock ticks")

        solo.togglePause()
        recorder.clear()
        solo.secondPassed()
        XCTAssertEqual(recorder.ticks, 0, "a paused game doesn't tick")

        let duel = GameModel(route: .daily(.sudoku, DayKey(year: 2026, month: 5, day: 11)),
                             store: try makeStore("ClockStart-multiplayer-tick"), haptics: haptics,
                             clockStart: .countdown(seconds: 1), sleep: { _ in })
        await duel.load()
        defer { duel.stop() }
        await duel.countdownTask?.value
        recorder.clear()
        duel.secondPassed()
        duel.secondPassed()
        XCTAssertEqual(duel.session?.elapsed, 2)
        XCTAssertEqual(recorder.ticks, 2)

        duel.togglePause()
        recorder.clear()
        duel.secondPassed()
        XCTAssertEqual(recorder.ticks, 0, "a paused round neither counts nor ticks")
        XCTAssertEqual(duel.session?.elapsed, 2)
    }

    func testMultiplayerCountdownIsTenSeconds() {
        XCTAssertEqual(ClockStart.multiplayer.countdownSeconds, 10)
    }
}
