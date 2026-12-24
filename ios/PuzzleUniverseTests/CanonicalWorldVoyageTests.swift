import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class CanonicalWorldVoyageTests: XCTestCase {
    let instant = Date(timeIntervalSince1970: 1_800_000_000)
    private func initial() -> SaveData {
        var value = SaveData()
        value.playerSeed = 42
        value.canonicalTimeZoneID = "Etc/UTC"
        value.tokens = TokenBank(stored: 10, since: instant)
        return value
    }

    @MainActor
    func testWorldRouteUsesRealSeedMasteryAndAcknowledgedCompletion() throws {
        var original = initial()
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first(where: { $0.levels.first?.kind.usesNumberPad == true }))
        let level = try XCTUnwrap(pack.levels.first)
        let attempt = UUID()
        let bytes = try JSONEncoder().encode(original)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: bytes,
            command: .start(.pack(level.ref), seed: 999), operationID: attempt, trustedDate: instant))
        if let index = Difficulty.allCases.firstIndex(of: level.difficulty), index > 0 {
            let prior = Difficulty.allCases[index - 1]
            original.stats[level.kind] = KindStats(started: 1, solved: 1, byDifficulty: [prior: DifficultyStats(solved: 1)])
        }
        var result = try ProgressStore.reduceCanonicalSolo(snapshot: JSONEncoder().encode(original),
            command: .start(.pack(level.ref), seed: 999), operationID: attempt, trustedDate: instant)
        XCTAssertEqual(result.session.puzzle, level.puzzle())
        let puzzle = result.session.puzzle
        for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
            result = try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
                command: .board(id: puzzle.id, expectedAttempt: attempt, action: .set(cell: cell, value: puzzle.solution[cell])),
                operationID: UUID(), trustedDate: instant, activeElapsed: 1)
            if result.session.completed { break }
        }
        XCTAssertTrue(result.session.completed)
        let completed = try JSONDecoder().decode(SaveData.self, from: result.snapshot)
        XCTAssertTrue(completed.packsSolved?[level.ref.packID]?.contains(level.ref.index) == true)
        XCTAssertTrue(result.eventIDs.contains("site:\(level.ref.packID):\(level.ref.index)"))
        XCTAssertNil(completed.canonicalAttemptIDs?[puzzle.id])
    }

    @MainActor
    func testCanonicalTravelAndVoyageAdvanceKeepHistoryAndCooldown() throws {
        var original = initial()
        let curated = ExpeditionCosmos(id: .curated)
        let bytes = try JSONEncoder().encode(original)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: bytes,
            command: .beginVoyage(expected: .curated), operationID: UUID(), trustedDate: instant))
        let moved = try ProgressStore.reduceCanonicalProgress(snapshot: bytes,
            command: .travel(kind: .latinSquare, cosmos: .curated), operationID: UUID(), trustedDate: instant)
        let traveled = try JSONDecoder().decode(SaveData.self, from: moved.snapshot)
        XCTAssertEqual(traveled.expeditionLocation, .latinSquare)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: moved.snapshot,
            command: .travel(kind: .takuzu, cosmos: .curated), operationID: UUID(), trustedDate: instant))
        // Legitimate already-completed route fixture; the actual reducer must still gate
        // progression, preserve historical maps, and reject stale identity/cooldown.
        original.packsSolved = Dictionary(uniqueKeysWithValues: curated.kinds.map {
            (curated.packID(for: $0), Set(curated.siteDifficulties(for: $0).indices))
        })
        let advanced = try ProgressStore.reduceCanonicalProgress(snapshot: JSONEncoder().encode(original),
            command: .beginVoyage(expected: .curated), operationID: UUID(), trustedDate: instant)
        let snapshot = try JSONDecoder().decode(SaveData.self, from: advanced.snapshot)
        let next = try XCTUnwrap(snapshot.expeditionCosmosHistory?.current)
        XCTAssertEqual(next, .voyageV2(started: Int64(instant.timeIntervalSince1970)))
        XCTAssertEqual(snapshot.packsSolved, original.packsSolved)
        XCTAssertTrue(advanced.events.contains("voyage-start:\(next.packID(for: .sudoku))"))
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: advanced.snapshot,
            command: .beginVoyage(expected: .curated), operationID: UUID(), trustedDate: instant))
        var finished = snapshot
        let current = ExpeditionCosmos(id: next)
        for kind in current.kinds { finished.packsSolved?[current.packID(for: kind)] = Set(current.siteDifficulties(for: kind).indices) }
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: JSONEncoder().encode(finished),
            command: .beginVoyage(expected: next), operationID: UUID(), trustedDate: instant.addingTimeInterval(1)))
        let later = try ProgressStore.reduceCanonicalProgress(snapshot: JSONEncoder().encode(finished),
            command: .beginVoyage(expected: next), operationID: UUID(), trustedDate: instant.addingTimeInterval(ExpeditionCosmos.cooldown))
        let history = try JSONDecoder().decode(SaveData.self, from: later.snapshot)
        XCTAssertTrue(history.expeditionCosmosHistory?.completed.contains(next) == true)
    }

    @MainActor
    func testProjectionCannotBeMutatedByLegacyWorldHelper() throws {
        let scope = CanonicalScope(cloudUser: "test", gamePlayer: "test", environment: .internalTest)
        let original = initial()
        let state = try CanonicalState(scope: scope, snapshot: JSONEncoder().encode(original))
        let store = ProgressStore.canonicalProjection()
        try store.showCanonical(CanonicalRead(state: state, versionToken: "1"))
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first)
        let level = try XCTUnwrap(pack.levels.first)
        store.markPackLevelSolved(level.ref)
        XCTAssertFalse(store.solvedLevels(in: pack.id).contains(level.ref.index))
        store.settings.haptics = false
        XCTAssertFalse(store.settings.haptics)
        try store.showCanonical(CanonicalRead(state: state, versionToken: "1"))
        XCTAssertFalse(store.settings.haptics, "Device-local presentation does not modify canonical progress")
    }

    @MainActor
    func testArchiveAdmissionUsesRealHistoricalSeed() throws {
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let day = calendar.day(at: instant).offset(by: -1)
        let kind = try XCTUnwrap(DailyChallenge.kinds(on: day, tier: .beginner, player: 42).first)
        let result = try ProgressStore.reduceCanonicalSolo(snapshot: JSONEncoder().encode(initial()),
            command: .start(.daily(kind, day, tier: .beginner), seed: 999), operationID: UUID(), trustedDate: instant)
        XCTAssertEqual(result.session.puzzle, DailyChallenge.puzzle(for: kind, day: day, tier: .beginner))
        XCTAssertEqual(result.session.dailyDay, day)
    }
}
