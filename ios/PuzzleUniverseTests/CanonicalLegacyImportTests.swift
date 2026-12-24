import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class CanonicalLegacyImportTests: XCTestCase {
    private let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "game", environment: .internalTest)
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    @MainActor
    func testRegularSourceOnlyNeverMockOrDev() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var legacy = SaveData()
        legacy.playerSeed = 42
        legacy.stats[.sudoku] = KindStats(started: 2, solved: 2, byDifficulty: [.beginner: DifficultyStats(solved: 2)])
        let bytes = try JSONEncoder().encode(legacy)
        defaults.set(bytes, forKey: ProgressStore.devSaveKey)
        defaults.set(bytes, forKey: "puzzle-universe.save.sample")
        guard case .fresh = CanonicalLegacyImport.inspect(defaults: defaults) else { return XCTFail("Dev/sample cannot be imported") }
        defaults.set(bytes, forKey: ProgressStore.playerSaveKey)
        guard case .eligible(let offer) = CanonicalLegacyImport.inspect(defaults: defaults) else { return XCTFail("Expected explicit legacy confirmation") }
        XCTAssertEqual(offer.progress.stats[.sudoku]?.byDifficulty?[.beginner]?.solved, 1)
        XCTAssertEqual(defaults.data(forKey: ProgressStore.playerSaveKey), bytes)
        defaults.set(["mock-product"], forKey: "logiverse.test-purchases")
        guard case .blocked = CanonicalLegacyImport.inspect(defaults: defaults) else { return XCTFail("Known mock provenance cannot upload") }
        XCTAssertEqual(defaults.data(forKey: ProgressStore.playerSaveKey), bytes)
    }

    @MainActor
    func testSanitizedOrdinaryProgressDoesNotCopyRewardsOrUnfinishedSessions() throws {
        var legacy = SaveData()
        legacy.playerSeed = 42
        legacy.stats[.sudoku] = KindStats(started: 3, solved: 2, bestTimes: [.beginner: 12],
            totalTime: 40, byDifficulty: [.beginner: DifficultyStats(solved: 2, totalTime: 40, unaided: 2)])
        let pack = try XCTUnwrap(PackCatalog.bundled.packs.first)
        legacy.packsSolved = [pack.id: [0], "unrecognized": [50]]
        legacy.dailyCompleted = ["2027-01-04": [.sudoku]]
        legacy.tokens = TokenBank(stored: 1, since: date, earned: 50)
        legacy.rewardedVoyages = [.voyageV2(started: 1)]
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 45)
        legacy.inProgress[puzzle.id] = GameSession(puzzle: puzzle)
        let safe = try XCTUnwrap(CanonicalLegacyImport.sanitized(legacy))
        XCTAssertEqual(safe.packsSolved, [pack.id: [0]])
        XCTAssertEqual(safe.stats[.sudoku]?.byDifficulty?[.beginner]?.solved, 1)
        XCTAssertTrue(safe.stats[.sudoku]?.bestTimes.isEmpty == true)
        XCTAssertTrue(safe.inProgress.isEmpty)
        XCTAssertTrue(safe.dailyCompleted.isEmpty)
        XCTAssertNil(safe.tokens)
        XCTAssertNil(safe.rewardedVoyages)
        let candidate = try CanonicalLegacyImport.candidate(scope: scope, date: date,
            eligible: .init(fingerprint: Data(repeating: 1, count: 32), progress: safe))
        let actual = try JSONDecoder().decode(SaveData.self, from: candidate.snapshot)
        XCTAssertEqual(actual.tokens?.stored, 10)
        XCTAssertEqual(actual.tokens?.reserve, 0)
        XCTAssertEqual(candidate.importedLegacyFingerprint, Data(repeating: 1, count: 32))
        XCTAssertTrue(candidate.receipts.isEmpty)
    }

    func testScopeClaimPersistsAndConflictingAccountCannotReuseSource() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("claims")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let original = Data(repeating: 4, count: 32)
        let claims = CanonicalLegacyClaims(file: file)
        try await claims.bind(fingerprint: original, scope: scope)
        let second = CanonicalLegacyClaims(file: file)
        try await second.bind(fingerprint: original, scope: scope)
        let other = CanonicalScope(cloudUser: "other", gamePlayer: "game", environment: .internalTest)
        let allowed = try await second.canBind(fingerprint: original, scope: other)
        XCTAssertFalse(allowed)
        do { try await second.bind(fingerprint: original, scope: other); XCTFail("Wrong scope") }
        catch { XCTAssertEqual(error as? CanonicalSyncError, .wrongAccount) }
    }
}
