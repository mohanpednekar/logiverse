import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

@MainActor
private final class SoundRecorder: GameSoundPlaying {
    var waves: [Data] = []
    var stops = 0
    func play(_ data: Data) { waves.append(data) }
    func stop() { stops += 1 }
}
@MainActor
private final class SoundTestHapticRecorder: HapticPlaying {
    var events: [HapticEvent] = []
    func prepare() {}
    func play(_ event: HapticEvent, pattern: HapticPattern) { events.append(event) }
    func stop() {}
}

final class GameSoundTests: XCTestCase {
    func testLegacySettingsDecodeAndSoundPreferenceRoundTrips() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"haptics":false,"highlightConflicts":true,"highlightPeers":true}"#.utf8))
        XCTAssertTrue(old.sounds)
        XCTAssertFalse(old.haptics)
        var changed = old
        changed.sounds = false
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(changed)), changed)
    }

    @MainActor
    func testSoundAndHapticsAreIndependentAndThemesReachPlayback() {
        let player = SoundRecorder(), vibrator = SoundTestHapticRecorder()
        var sounds = true, pulses = false, now = 0.0
        let audio = GameSounds(player: player, isEnabled: { sounds }, isActive: { true }, clock: { now })
        let haptics = Haptics(player: vibrator, isEnabled: { pulses }, reduceMotion: { false }, sound: audio, clock: { now })
        haptics.play(.place, soundTheme: .water)
        XCTAssertEqual(player.waves, [SoundEffects.wav(for: .place, theme: .water)])
        XCTAssertTrue(vibrator.events.isEmpty)
        now += 3; sounds = false; pulses = true
        haptics.play(.place)
        XCTAssertEqual(player.waves.count, 1)
        XCTAssertEqual(vibrator.events, [.place])
        now += 3; sounds = true
        haptics.play(.toggle, playsSound: false)
        XCTAssertEqual(player.waves.count, 1)
        XCTAssertEqual(vibrator.events, [.place, .toggle])
    }

    @MainActor
    func testCelebrationsProtectSoundAndStopWhenLeavingOrInactive() {
        let recorder = SoundRecorder()
        var now = 0.0, active = true
        let sounds = GameSounds(player: recorder, isEnabled: { true }, isActive: { active }, clock: { now })
        sounds.play(.solved)
        now += 0.01; sounds.play(.paint)
        XCTAssertEqual(recorder.waves.count, 1)
        sounds.stop(.solved)
        XCTAssertEqual(recorder.stops, 1)
        now += 0.01; sounds.play(.paint)
        XCTAssertEqual(recorder.waves.count, 2)
        active = false; sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 2)
        XCTAssertEqual(recorder.stops, 2)
    }

    @MainActor
    func testLowerPriorityCueCannotCutOffAudibleTail() {
        let recorder = SoundRecorder()
        var now = 0.0
        let sounds = GameSounds(player: recorder, isEnabled: { true }, isActive: { true }, clock: { now })
        sounds.play(.place)
        now = 0.001; sounds.play(.clockTick)
        XCTAssertEqual(recorder.waves.count, 1, "ambient tick cannot interrupt a placement")
        now = 0.08; sounds.play(.clockTick)
        XCTAssertEqual(recorder.waves.count, 2)
        now = 1.0; sounds.play(.lineComplete)
        now = 1.13; sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 3, "chime survives beyond haptic hold")
        now = 1.26; sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 4)
        now = 1.27; sounds.play(.conflict)
        XCTAssertEqual(recorder.waves.count, 5, "higher priority cue may preempt")
    }

    @MainActor
    func testInterruptionsStopAndNeverAutomaticallyReplay() {
        let recorder = SoundRecorder()
        let sounds = GameSounds(player: recorder, isEnabled: { true }, isActive: { true }, clock: { 1 })
        sounds.play(.solved)
        sounds.interruption(began: true)
        XCTAssertEqual(recorder.stops, 1)
        sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 1)
        // An end notification is not guaranteed after suspension. Returning active does not replay.
        sounds.becameActive()
        XCTAssertEqual(recorder.waves.count, 1)
        sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 2)
    }

    @MainActor
    func testActualPackAndResumeAndCosmicRoutesUseMatchingPalettes() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "GameSound-route"))
        defer { defaults.removePersistentDomain(forName: "GameSound-route") }
        let store = ProgressStore(defaults: defaults)
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first { $0.regionID == "east-asia" })
        let level = try XCTUnwrap(pack.levels.first)
        let route = GameRoute.pack(level.ref)
        XCTAssertEqual(route.soundTheme(in: store), .eastAsia)
        let puzzle = level.puzzle()
        store.save(GameSession(puzzle: puzzle, packLevel: level.ref))
        XCTAssertEqual(GameRoute.resume(puzzle.id).soundTheme(in: store), .eastAsia)
        XCTAssertEqual(GameRoute.expedition(.init(packID: Expedition.packID(for: .sudoku), index: 0))
            .soundTheme(in: store), .cosmic)
        XCTAssertEqual(GameRoute.league(.init(day: DayKey(year: 2026, month: 12, day: 21), number: 1))
            .soundTheme(in: store), .cosmic)
    }

    @MainActor
    func testOrdinaryBoardInputUsesPuzzleTheme() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "GameSound-model"))
        defer { defaults.removePersistentDomain(forName: "GameSound-model") }
        let store = ProgressStore(defaults: defaults)
        let recorder = SoundRecorder()
        let audio = GameSounds(player: recorder, isEnabled: { true }, isActive: { true })
        let haptics = Haptics(player: SoundTestHapticRecorder(), isEnabled: { false }, sound: audio)
        let model = GameModel(route: .new(.sudoku, .easy), store: store, haptics: haptics)
        await model.load()
        defer { model.stop() }
        let puzzle = try XCTUnwrap(model.puzzle)
        let cell = try XCTUnwrap((0..<puzzle.cellCount).first { puzzle.givens[$0] == nil })
        model.tap(cell)
        XCTAssertEqual(recorder.waves.last, SoundEffects.wav(for: .select, theme: .number))
    }
}
