import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalSyncTests: XCTestCase {
    let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "player", environment: .internalTest)

    func initial() throws -> CanonicalState {
        try CanonicalState(scope: scope, snapshot: Data([1]))
    }

    // Test-only deterministic digest; the Apple transport uses SHA-256.
    nonisolated static func testDigest(_ value: Data) -> Data {
        Data(repeating: value.reduce(UInt8(0), { $0 &+ $1 }), count: 32)
    }

    func pending(_ state: CanonicalState, event: String = "attempt:puzzle:try-1",
                 id: UUID = UUID(), overrideDigest: UInt8? = nil, notAfter: Date? = nil) -> CanonicalPending {
        let proposed = Data([2])
        let unhashed = CanonicalPending(intent: CanonicalIntent(scope: state.scope, id: id,
            parentRevision: state.revision, writer: state.writer!, fingerprint: Data(), eventIDs: [event], notAfter: notAfter),
            proposedSnapshot: proposed)
        let digest = overrideDigest.map { Data(repeating: $0, count: 32) } ??
            Self.testDigest(try! unhashed.fingerprintInput())
        return CanonicalPending(intent: CanonicalIntent(scope: state.scope, id: id,
            parentRevision: state.revision, writer: state.writer!, fingerprint: digest, eventIDs: [event], notAfter: notAfter),
            proposedSnapshot: proposed)
    }

    func testWriterFenceAndNoAutomaticTakeover() throws {
        let a = UUID(), b = UUID()
        let first = try initial().acquire(deviceID: a, expectedRevision: 0)
        let old = pending(first)
        XCTAssertThrowsError(try first.acquire(deviceID: b, expectedRevision: first.revision))
        let second = try first.acquire(deviceID: b, expectedRevision: first.revision, takingOver: true)
        XCTAssertEqual(second.writer?.deviceID, b)
        XCTAssertEqual(second.writerEpoch, first.writerEpoch + 1)
        XCTAssertThrowsError(try second.applying(old.intent, snapshot: old.proposedSnapshot))
        let forgedParent = CanonicalIntent(scope: scope, id: UUID(), parentRevision: second.revision,
                                           writer: first.writer!, fingerprint: old.intent.fingerprint, eventIDs: ["new"])
        XCTAssertThrowsError(try second.applying(forgedParent, snapshot: Data([2]))) { error in
            XCTAssertEqual(error as? CanonicalSyncError, .staleWriter)
        }
        let released = try second.release(writer: second.writer!, expectedRevision: second.revision)
        let third = try released.acquire(deviceID: a, expectedRevision: released.revision)
        XCTAssertEqual(third.writerEpoch, second.writerEpoch + 1)
        XCTAssertEqual(third.snapshot, first.snapshot)
    }

    func testExactlyOnceAcrossRestartAndDifferentOperationIDs() throws {
        let first = try initial().acquire(deviceID: UUID(), expectedRevision: 0)
        let op = pending(first)
        let spent = try first.applying(op.intent, snapshot: op.proposedSnapshot)
        let decoded = try JSONDecoder().decode(CanonicalState.self, from: JSONEncoder().encode(spent))
        XCTAssertEqual(try decoded.applying(op.intent, snapshot: op.proposedSnapshot), spent)
        XCTAssertEqual(try decoded.receipt(for: op.intent)?.committedRevision, spent.revision)
        let duplicate = pending(spent)
        XCTAssertThrowsError(try decoded.applying(duplicate.intent, snapshot: Data([9]))) { error in
            XCTAssertEqual(error as? CanonicalSyncError, .duplicateEvent)
        }
        let changed = pending(spent, event: "new", id: op.intent.id, overrideDigest: 4)
        XCTAssertThrowsError(try decoded.applying(changed.intent, snapshot: Data([9]))) { error in
            XCTAssertEqual(error as? CanonicalSyncError, .operationCollision)
        }
    }

    func testMutationDigestIsBoundToProposedSnapshotAndExactTransition() throws {
        let first = try initial().acquire(deviceID: UUID(), expectedRevision: 0)
        let operation = pending(first)
        XCTAssertNoThrow(try operation.validateFingerprint(using: Self.testDigest))
        let changed = CanonicalPending(intent: operation.intent, proposedSnapshot: Data([9]))
        XCTAssertThrowsError(try changed.validateFingerprint(using: Self.testDigest))
        let committed = try first.applying(operation.intent, snapshot: operation.proposedSnapshot)
        XCTAssertNoThrow(try committed.validateTransition(from: first))
        var raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode(committed)) as! [String: Any]
        raw["writerEpoch"] = 0
        let corrupt = try JSONDecoder().decode(CanonicalState.self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertThrowsError(try corrupt.validateTransition(from: first))
    }

    func testAccountAndEnvironmentDoNotCross() throws {
        let value = try initial()
        XCTAssertThrowsError(try value.validate(scope: .init(cloudUser: "other", gamePlayer: "player", environment: .internalTest)))
        XCTAssertThrowsError(try value.validate(scope: .init(cloudUser: "cloud", gamePlayer: "other", environment: .internalTest)))
        XCTAssertThrowsError(try value.validate(scope: .init(cloudUser: "cloud", gamePlayer: "player", environment: .production)))
        let data = try JSONEncoder().encode(value)
        var fields = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        fields["schema"] = 99
        let future = try JSONDecoder().decode(CanonicalState.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertThrowsError(try future.validate(scope: scope)) { error in
            XCTAssertEqual(error as? CanonicalSyncError, .unsupportedSchema)
        }
    }

    func testResponseLostAfterServerCommitRecoveredExactlyOnce() async throws {
        let first = try initial().acquire(deviceID: UUID(), expectedRevision: 0)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("journal")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let journal = FileCanonicalJournal(file: file)
        let cloud = TestCloud(first, dropAfterCommit: true)
        let op = pending(first)
        let client = CanonicalCommitter(scope: scope, storage: cloud, journal: journal, digest: Self.testDigest)
        do { _ = try await client.commit(op); XCTFail("Expected lost acknowledgement") }
        catch { }
        let savedIntent = try await journal.read()
        XCTAssertEqual(savedIntent, op)
        let second = CanonicalCommitter(scope: scope, storage: cloud, journal: FileCanonicalJournal(file: file), digest: Self.testDigest)
        let acknowledged = try await second.recover()
        XCTAssertEqual(acknowledged?.state.snapshot, op.proposedSnapshot)
        XCTAssertEqual(acknowledged?.state.receipts.count, 1)
        let commits = await cloud.commits
        XCTAssertEqual(commits, 1)
        let cleared = try await journal.read()
        XCTAssertNil(cleared)
    }

    func testExpiredUnacknowledgedCandidateIsNotReplayedButExistingReceiptStillRecovers() async throws {
        let first = try initial().acquire(deviceID: UUID(), expectedRevision: 0)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("journal")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let journal = FileCanonicalJournal(file: file)
        let expiry = Date(timeIntervalSince1970: 100)
        let operation = pending(first, event: "league-try:1", notAfter: expiry)
        let cloud = TestCloud(first)
        try await journal.write(operation)
        let expired = CanonicalCommitter(scope: scope, storage: cloud, journal: journal,
            digest: Self.testDigest, confirmedTime: { expiry.addingTimeInterval(1) })
        let recovered = try await expired.recover()
        XCTAssertEqual(recovered?.state, first)
        let expiredCommits = await cloud.commits
        XCTAssertEqual(expiredCommits, 0)
        let cleared = try await journal.read()
        XCTAssertNil(cleared)
        // Loss after commit still resolves the existing authoritative receipt, not a retry.
        let committed = try first.applying(operation.intent, snapshot: operation.proposedSnapshot)
        await cloud.setState(committed)
        try await journal.write(operation)
        let acknowledged = try await expired.recover()
        XCTAssertEqual(acknowledged?.state, committed)
        XCTAssertEqual(acknowledged?.state.receipts.count, 1)
    }

    func testUnavailableAndStaleIntentNeverOverwrite() async throws {
        let first = try initial().acquire(deviceID: UUID(), expectedRevision: 0)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("journal")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let journal = FileCanonicalJournal(file: file)
        let cloud = TestCloud(first)
        let op = pending(first)
        await cloud.setUnavailable(true)
        let client = CanonicalCommitter(scope: scope, storage: cloud, journal: journal, digest: Self.testDigest)
        do { _ = try await client.commit(op); XCTFail("Expected unavailable") } catch { }
        await cloud.setUnavailable(false)
        let handoff = try first.acquire(deviceID: UUID(), expectedRevision: first.revision, takingOver: true)
        await cloud.setState(handoff)
        do { _ = try await client.recover(); XCTFail("Expected stale") }
        catch { XCTAssertEqual(error as? CanonicalSyncError, .staleRevision) }
        let canonical = try await cloud.load()
        let pending = try await journal.read()
        XCTAssertEqual(canonical?.state, handoff)
        XCTAssertEqual(pending, op)
    }
}

/// A deterministic test-only CAS storage, not a production/local fallback.
private actor TestCloud: CanonicalStorage {
    private var state: CanonicalState
    private var unavailable = false
    private var dropAfterCommit: Bool
    private(set) var commits = 0
    init(_ state: CanonicalState, dropAfterCommit: Bool = false) {
        self.state = state
        self.dropAfterCommit = dropAfterCommit
    }
    func setUnavailable(_ value: Bool) { unavailable = value }
    func setState(_ value: CanonicalState) { state = value }
    func load() throws -> CanonicalRead? {
        if unavailable { throw CanonicalSyncError.ambiguousCommit }
        return CanonicalRead(state: state, versionToken: String(state.revision))
    }
    func compareAndSwap(expected: CanonicalRead?, replacing: CanonicalState) throws -> CanonicalRead {
        guard try load() == expected else { throw CanonicalSyncError.staleRevision }
        state = replacing
        commits += 1
        if dropAfterCommit {
            dropAfterCommit = false
            throw CanonicalSyncError.ambiguousCommit
        }
        return try load()!
    }
}
