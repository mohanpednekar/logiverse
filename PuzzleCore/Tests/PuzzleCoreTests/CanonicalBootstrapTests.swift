import Foundation
import XCTest
@testable import PuzzleCore

#if !os(WASI)
final class CanonicalBootstrapTests: XCTestCase {
    private let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "game", environment: .internalTest)

    func testLostCreateAcknowledgementAndRelaunchNeverCreatesAgain() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bootstrap")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let cloud = BootstrapTestCloud()
        let journal = FileCanonicalBootstrapJournal(file: file)
        let candidate = try CanonicalState(scope: scope, snapshot: Data([7]))
        let bootstrap = CanonicalBootstrapper(scope: scope, storage: cloud, journal: journal)
        await cloud.failAfterCreate()
        do { _ = try await bootstrap.create(candidate); XCTFail("Expected uncertain result") } catch {}
        let saved = try await journal.read()
        XCTAssertEqual(saved, candidate)
        await cloud.restoreNetwork()
        let resumed = CanonicalBootstrapper(scope: scope, storage: cloud, journal: FileCanonicalBootstrapJournal(file: file))
        let acknowledged = try await resumed.discover()
        XCTAssertEqual(acknowledged?.state, candidate)
        let writes = await cloud.writes
        XCTAssertEqual(writes, 1)
        let cleared = try await journal.read()
        XCTAssertNil(cleared)
    }

    func testExistingCanonicalWinsAndForeignJournalIsRefused() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bootstrap")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let existing = try CanonicalState(scope: scope, snapshot: Data([9]))
        let cloud = BootstrapTestCloud(existing)
        let journal = FileCanonicalBootstrapJournal(file: file)
        let proposed = try CanonicalState(scope: scope, snapshot: Data([7]))
        let bootstrap = CanonicalBootstrapper(scope: scope, storage: cloud, journal: journal)
        let found = try await bootstrap.create(proposed)
        XCTAssertEqual(found.state, existing)
        let writes = await cloud.writes
        XCTAssertEqual(writes, 0)
        let other = try CanonicalState(scope: .init(cloudUser: "other", gamePlayer: "game", environment: .internalTest), snapshot: Data([1]))
        try await journal.write(other)
        do { _ = try await bootstrap.discover(); XCTFail("Foreign pending candidate") }
        catch { XCTAssertEqual(error as? CanonicalSyncError, .wrongAccount) }
        let remains = try await journal.read()
        XCTAssertEqual(remains, other)
    }

    func testClaimAcknowledgementLossRecoversJournalAndDoesNotCreateBeforeVerification() async throws {
        let fingerprint = Data(repeating: 4, count: 32)
        let owner = Data(repeating: 7, count: 32)
        let claimStore = BootstrapTestClaims()
        let cloud = BootstrapTestCloud()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bootstrap")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let journal = FileCanonicalBootstrapJournal(file: file)
        let candidate = try CanonicalState(scope: scope, snapshot: Data([7]), importedLegacyFingerprint: fingerprint)
        let prepare: @Sendable (Data) async throws -> Void = {
            try await CanonicalLegacyClaimPolicy.reserve(fingerprint: $0, owner: owner, storage: claimStore)
        }
        let bootstrap = CanonicalBootstrapper(scope: scope, storage: cloud, journal: journal, prepareImportedClaim: prepare)
        await claimStore.loseReplyAndNetwork()
        do { _ = try await bootstrap.create(candidate); XCTFail("Claim unconfirmed") } catch {}
        let pending = try await journal.read()
        XCTAssertEqual(pending, candidate)
        let before = await cloud.writes
        XCTAssertEqual(before, 0)
        await claimStore.restore()
        let resumed = CanonicalBootstrapper(scope: scope, storage: cloud, journal: journal, prepareImportedClaim: prepare)
        let result = try await resumed.discover()
        XCTAssertEqual(result?.state, candidate)
        let writes = await cloud.writes
        let claimWrites = await claimStore.writes
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(claimWrites, 1)
        do {
            try await CanonicalLegacyClaimPolicy.reserve(fingerprint: fingerprint, owner: Data(repeating: 8, count: 32), storage: claimStore)
            XCTFail("Another Game Center owner cannot reuse this source")
        } catch { XCTAssertEqual(error as? CanonicalSyncError, .wrongAccount) }
        let stored = try await claimStore.loadLegacyClaimOwner(fingerprint: fingerprint)
        XCTAssertEqual(stored, owner)
    }

    func testClaimLostReplyRecoveredImmediatelyAndCannotOverwrite() async throws {
        let owner = Data(repeating: 7, count: 32)
        let fingerprint = Data(repeating: 4, count: 32)
        let claimStore = BootstrapTestClaims()
        await claimStore.loseReplyOnly()
        try await CanonicalLegacyClaimPolicy.reserve(fingerprint: fingerprint, owner: owner, storage: claimStore)
        try await CanonicalLegacyClaimPolicy.reserve(fingerprint: fingerprint, owner: owner, storage: claimStore)
        let writes = await claimStore.writes
        XCTAssertEqual(writes, 1)
        do {
            try await CanonicalLegacyClaimPolicy.reserve(fingerprint: fingerprint, owner: Data(repeating: 8, count: 32), storage: claimStore)
            XCTFail("Existing owner is immutable")
        } catch { XCTAssertEqual(error as? CanonicalSyncError, .wrongAccount) }
    }

    func testVerifiedEmptyOnlyNotNetworkFailure() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("bootstrap")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let cloud = BootstrapTestCloud()
        let journal = FileCanonicalBootstrapJournal(file: file)
        let bootstrap = CanonicalBootstrapper(scope: scope, storage: cloud, journal: journal)
        await cloud.setUnavailable()
        do { _ = try await bootstrap.discover(); XCTFail("Unavailable isn't empty") } catch {}
        let candidate = try CanonicalState(scope: scope, snapshot: Data([1]))
        do { _ = try await bootstrap.create(candidate); XCTFail("Unavailable isn't empty") } catch {}
        let saved = try await journal.read()
        XCTAssertNil(saved)
        await cloud.restoreNetwork()
        let empty = try await bootstrap.discover()
        XCTAssertNil(empty)
    }
}

private actor BootstrapTestCloud: CanonicalStorage {
    private var state: CanonicalState?
    private var unavailable = false
    private var dropAfterCreate = false
    private(set) var writes = 0
    init(_ value: CanonicalState? = nil) { state = value }
    func setUnavailable() { unavailable = true }
    func restoreNetwork() { unavailable = false }
    func failAfterCreate() { dropAfterCreate = true }
    func load() throws -> CanonicalRead? {
        if unavailable { throw CanonicalSyncError.ambiguousCommit }
        return state.map { CanonicalRead(state: $0, versionToken: String($0.revision)) }
    }
    func compareAndSwap(expected: CanonicalRead?, replacing: CanonicalState) throws -> CanonicalRead {
        guard try load() == expected else { throw CanonicalSyncError.staleRevision }
        state = replacing
        writes += 1
        if dropAfterCreate {
            unavailable = true
            dropAfterCreate = false
            throw CanonicalSyncError.ambiguousCommit
        }
        return CanonicalRead(state: replacing, versionToken: String(replacing.revision))
    }
}
private actor BootstrapTestClaims: CanonicalLegacyClaimStorage {
    private var claims: [Data: Data] = [:]
    private var unavailable = false
    private var loseReply = false
    private var loseNetwork = false
    private(set) var writes = 0
    func loseReplyOnly() { loseReply = true }
    func loseReplyAndNetwork() { loseReply = true; loseNetwork = true }
    func restore() { unavailable = false }
    func loadLegacyClaimOwner(fingerprint: Data) throws -> Data? {
        if unavailable { throw CanonicalSyncError.ambiguousCommit }
        return claims[fingerprint]
    }
    func insertLegacyClaim(fingerprint: Data, owner: Data) throws {
        guard try loadLegacyClaimOwner(fingerprint: fingerprint) == nil else { throw CanonicalSyncError.staleRevision }
        claims[fingerprint] = owner
        writes += 1
        if loseReply {
            loseReply = false
            unavailable = loseNetwork
            throw CanonicalSyncError.ambiguousCommit
        }
    }
}
#endif
