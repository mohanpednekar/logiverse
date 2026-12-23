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
    func testInterruptionsStopAndNeverAutomaticallyReplay() {
        let recorder = SoundRecorder()
        let sounds = GameSounds(player: recorder, isEnabled: { true }, isActive: { true }, clock: { 1 })
        sounds.play(.solved)
        sounds.interruption(began: true)
        XCTAssertEqual(recorder.stops, 1)
        sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 1)
        sounds.interruption(began: false)
        XCTAssertEqual(recorder.waves.count, 1)
        sounds.play(.place)
        XCTAssertEqual(recorder.waves.count, 2)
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
