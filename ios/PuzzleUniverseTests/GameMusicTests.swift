import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

@MainActor
private final class MusicRecorder: GameMusicPlaying {
    var starts: [Data] = []
    var volumes: [Float] = []
    var stops = 0
    func crossfade(to data: Data, volume: Float) -> Bool {
        starts.append(data); volumes.append(volume); return true
    }
    func setVolume(_ volume: Float) { volumes.append(volume) }
    func stop() { stops += 1 }
}

private actor HeldMusicRender {
    var continuation: CheckedContinuation<Data, Never>?
    var pending: Bool { continuation != nil }
    func render(_ theme: SoundTheme) async -> Data {
        await withCheckedContinuation { continuation = $0 }
    }
    func release() { continuation?.resume(returning: Data([1])); continuation = nil }
}

final class GameMusicTests: XCTestCase {
    func testLegacyMusicIsOptInAndVolumeRoundTrips() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"haptics":false,"highlightConflicts":true,"highlightPeers":true}"#.utf8))
        XCTAssertFalse(old.music)
        XCTAssertEqual(old.ambientVolume, 0.25)
        XCTAssertTrue(old.sounds)
        var changed = old
        changed.music = true
        changed.ambientVolume = 0.7
        XCTAssertFalse(changed.haptics)
        XCTAssertTrue(changed.sounds)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(changed)), changed)
        changed.ambientVolume = 2
        XCTAssertEqual(changed.ambientVolume, 1)
    }

    @MainActor
    private func waitFor(_ music: GameMusic, _ theme: SoundTheme) async {
        for _ in 0..<100 {
            if music.playingTheme == theme { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("The \(theme) loop never started")
    }

    @MainActor
    func testThemeChangesDeduplicateAndVolumeDoesNotRestart() async {
        let player = MusicRecorder()
        let music = GameMusic(player: player, renderer: { Data($0.rawValue.utf8) })
        music.setActive(true)
        XCTAssertNil(music.playingTheme)
        music.preferences(enabled: true, volume: 0.25)
        await waitFor(music, .cosmic)
        music.setTheme(.cosmic)
        music.preferences(enabled: true, volume: 2)
        XCTAssertEqual(player.starts.count, 1)
        XCTAssertEqual(player.volumes.last, 1)
        music.setTheme(.water)
        music.setTheme(.number)
        await waitFor(music, .number)
        XCTAssertEqual(player.starts, [Data("cosmic".utf8), Data("number".utf8)])
        music.preferences(enabled: false, volume: 0.25)
        XCTAssertNil(music.playingTheme)
    }

    @MainActor
    func testLifecycleAndAdSuppressionCannotRestartUnwantedAudio() async {
        let player = MusicRecorder()
        let music = GameMusic(player: player, renderer: { Data($0.rawValue.utf8) })
        music.setActive(true); music.preferences(enabled: true, volume: 0.25)
        await waitFor(music, .cosmic)
        music.routeLost()
        music.setTheme(.water)
        XCTAssertNil(music.playingTheme)
        music.routeConnected()
        await waitFor(music, .water)
        let a = UUID(), b = UUID()
        music.suppress(a, true); music.suppress(b, true)
        music.suppress(a, false)
        XCTAssertNil(music.playingTheme)
        music.suppress(b, false)
        await waitFor(music, .water)
        music.interruption(began: true)
        music.setActive(false); music.setActive(true)
        XCTAssertNil(music.playingTheme)
        music.interruption(began: false, shouldResume: true)
        await waitFor(music, .water)
        music.interruption(began: true)
        music.interruption(began: false, shouldResume: false)
        XCTAssertNil(music.playingTheme)
        music.preferences(enabled: false, volume: 0.25)
        music.preferences(enabled: true, volume: 0.25)
        await waitFor(music, .water)
        music.setActive(false)
        XCTAssertNil(music.playingTheme)
    }

    @MainActor
    func testResumedPackThemePersistsUntilLeavingCompletedRoute() async throws {
        let suite = "GameMusic-route-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProgressStore(defaults: defaults)
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first { $0.regionID == "east-asia" })
        let level = try XCTUnwrap(pack.levels.first)
        let puzzle = level.puzzle()
        store.save(GameSession(puzzle: puzzle, packLevel: level.ref))

        let player = MusicRecorder()
        let music = GameMusic(player: player, renderer: { Data($0.rawValue.utf8) })
        music.setActive(true); music.preferences(enabled: true, volume: 0.25)
        let resume = GameRoute.resume(puzzle.id)
        music.setRoute(resume, in: store)
        await waitFor(music, .eastAsia)
        store.clearSession(id: puzzle.id)
        music.setRoute(resume, in: store)
        XCTAssertEqual(music.playingTheme, .eastAsia)
        XCTAssertEqual(player.starts.count, 1)

        music.setRoute(nil, in: store)
        await waitFor(music, .cosmic)
        music.setRoute(.new(.sudoku, .easy), in: store)
        await waitFor(music, .number)
        XCTAssertEqual(player.starts, [Data("eastAsia".utf8), Data("cosmic".utf8), Data("number".utf8)])
    }

    @MainActor
    func testDisabledMusicDoesNotPlayLateRender() async {
        let player = MusicRecorder(), held = HeldMusicRender()
        let music = GameMusic(player: player, renderer: { await held.render($0) })
        music.setActive(true); music.preferences(enabled: true, volume: 0.25)
        for _ in 0..<100 {
            if await held.pending { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        let pending = await held.pending
        XCTAssertTrue(pending)
        music.preferences(enabled: false, volume: 0.25)
        await held.release()
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(player.starts.isEmpty)
        XCTAssertNil(music.playingTheme)
    }
}
