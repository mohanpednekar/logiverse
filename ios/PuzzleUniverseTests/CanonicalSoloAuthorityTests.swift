import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class CanonicalSoloAuthorityTests: XCTestCase {
    private let scope = CanonicalScope(cloudUser: "icloud-test", gamePlayer: "game-test", environment: .internalTest)
    private let date = DayKey(year: 2027, month: 1, day: 4).date()

    private func initialState() throws -> CanonicalState {
        var save = SaveData()
        save.playerSeed = 42
        save.tokens = TokenBank(stored: 10, since: date)
        return try CanonicalState(scope: scope, snapshot: JSONEncoder().encode(save))
    }

    @MainActor
    func testLostStartAcknowledgementKeepsOldBoardAndRecoversExactlyOnce() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = FileCanonicalJournal(file: dir.appendingPathComponent("journal"))
        let storage = SoloTestCAS(try initialState())
        let controller = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
                                                journal: journal, trustedDate: { [date] in date })
        await controller.connect()
        XCTAssertTrue(controller.mayMutate)
        let before = controller.confirmed
        await storage.loseNextAcknowledgement()
        do {
            try await controller.start(.new(.sudoku, .beginner))
            XCTFail("The simulated network did not acknowledge this start")
        } catch {}
        XCTAssertEqual(controller.phase, .blocked)
        XCTAssertEqual(controller.confirmed, before)
        XCTAssertNil(controller.admittedSession)
        let pending = try await journal.read()
        XCTAssertNotNil(pending)

        await controller.connect()
        XCTAssertTrue(controller.mayMutate)
        let after = try XCTUnwrap(controller.confirmed)
        let save = try JSONDecoder().decode(SaveData.self, from: after.state.snapshot)
        XCTAssertEqual(save.tokens?.stored, 9)
        XCTAssertEqual(save.inProgress.count, 1)
        XCTAssertEqual(after.state.receipts.count, 1)
        let cleared = try await journal.read()
        XCTAssertNil(cleared)
        let id = try XCTUnwrap(save.inProgress.keys.first)
        controller.resume(id: id)
        XCTAssertEqual(controller.admittedSession, save.inProgress[id])
    }

    @MainActor
    func testMockPurchaseLostAckAndRepeatRefillPreserveLedger() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = SoloTestCAS(try initialState())
        let authority = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("commerce")), trustedDate: { [date] in date }, allowMockCommerce: true)
        let store = ProgressStore.canonicalProjection()
        await authority.connect()
        try store.showCanonical(try XCTUnwrap(authority.confirmed))
        let id = UUID()
        await storage.loseNextAcknowledgement()
        let pending = await authority.perform(.mockPurchase(.glimmer, receipt: id), in: store)
        XCTAssertFalse(pending)
        XCTAssertEqual(store.tokensNow.reserve, 0)
        await authority.reconnect(in: store)
        XCTAssertEqual(store.tokensNow.reserve, 50)
        let duplicate = await authority.perform(.mockPurchase(.glimmer, receipt: id), in: store)
        XCTAssertFalse(duplicate)
        XCTAssertEqual(store.tokensNow.reserve, 50)
        try await authority.start(.new(.sudoku, .beginner))
        try store.showCanonical(try XCTUnwrap(authority.confirmed))
        XCTAssertEqual(store.tokensNow.stored, 9)
        let refilled = await authority.perform(.refillVault, in: store)
        XCTAssertTrue(refilled)
        XCTAssertEqual(store.tokensNow.stored, 10)
        XCTAssertEqual(store.tokensNow.reserve, 49)
        let repeated = await authority.perform(.refillVault, in: store)
        XCTAssertFalse(repeated)
        XCTAssertEqual(store.tokensNow.reserve, 49)
    }

    @MainActor
    func testMockEntitlementAdmissionAndProductionIsolation() throws {
        let initial = try initialState().snapshot
        let id = UUID()
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: initial,
            command: .mockPurchase(.annual, receipt: id), operationID: UUID(), trustedDate: date))
        let bought = try ProgressStore.reduceCanonicalProgress(snapshot: initial,
            command: .mockPurchase(.annual, receipt: id), operationID: UUID(), trustedDate: date, mockScope: scope)
        let decoded = try JSONDecoder().decode(SaveData.self, from: bought.snapshot)
        XCTAssertEqual(decoded.tokens?.plan, .infinity)
        XCTAssertTrue(decoded.canonicalMockCommerce?.hasEternity == true)
        XCTAssertTrue(decoded.dailyPrecleared?.values.contains(where: { !$0.isEmpty }) == true)
        let denied = CanonicalScope(cloudUser: "icloud-test", gamePlayer: "other", environment: .internalTest)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: bought.snapshot,
            command: .refresh, operationID: UUID(), trustedDate: date, mockScope: denied))
        let attempt = try ProgressStore.reduceCanonicalSolo(snapshot: bought.snapshot,
            command: .start(.new(.sudoku, .beginner), seed: 42), operationID: UUID(), trustedDate: date, mockScope: scope)
        XCTAssertEqual(attempt.photonCost, 0)
        let refunded = try ProgressStore.reduceCanonicalProgress(snapshot: attempt.snapshot,
            command: .mockRefundAnnual, operationID: UUID(), trustedDate: date, mockScope: scope)
        let after = try JSONDecoder().decode(SaveData.self, from: refunded.snapshot)
        XCTAssertEqual(after.tokens?.plan, .standard)
        XCTAssertFalse(after.canonicalMockCommerce?.hasEternity ?? true)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalProgress(snapshot: refunded.snapshot,
            command: .mockPurchase(.annual, receipt: id), operationID: UUID(), trustedDate: date, mockScope: scope))
    }

    @MainActor
    func testActualGameModelAdmissionMoveRestartAndSolve() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cloud = SoloTestCAS(try initialState())
        let authority = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: cloud,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("model")), trustedDate: { [date] in date })
        await authority.connect()
        let store = ProgressStore.canonicalProjection()
        try store.showCanonical(try XCTUnwrap(authority.confirmed))
        let model = GameModel(route: .new(.sudoku, .beginner), store: store, authority: authority)
        await model.load()
        defer { model.stop() }
        XCTAssertEqual(store.tokensNow.stored, 9)
        let before = try XCTUnwrap(model.session)
        let cell = try XCTUnwrap(before.puzzle.givens.firstIndex(where: { $0 == nil }))
        model.tap(cell)
        model.enter(before.puzzle.solution[cell])
        XCTAssertTrue(model.onlinePending)
        XCTAssertNil(model.session?.entries[cell]) // no optimistic board publication
        for _ in 0..<1000 where model.onlinePending { await Task.yield() }
        XCTAssertFalse(model.onlinePending)
        XCTAssertEqual(model.session?.entries[cell], before.puzzle.solution[cell])
        model.restartCanonical()
        XCTAssertTrue(model.onlinePending)
        for _ in 0..<1000 where model.onlinePending { await Task.yield() }
        XCTAssertFalse(model.onlinePending)
        XCTAssertEqual(store.tokensNow.stored, 8)
        XCTAssertNil(model.session?.entries[cell])
        let puzzle = try XCTUnwrap(model.session?.puzzle)
        for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
            model.tap(cell)
            model.enter(puzzle.solution[cell])
            for _ in 0..<1000 where model.onlinePending { await Task.yield() }
        XCTAssertFalse(model.onlinePending)
            if model.showCompletion { break }
        }
        XCTAssertTrue(model.showCompletion)
        XCTAssertEqual(store.stats(for: .sudoku).solved, 1)
        XCTAssertEqual(store.tokensNow.stored, 8)
    }

    @MainActor
    func testGracefulReleasePermitsOrdinaryNextDeviceWithoutTakeover() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = SoloTestCAS(try initialState())
        let first = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("first")), trustedDate: { [date] in date })
        let next = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("next")), trustedDate: { [date] in date })
        await first.connect()
        try await first.start(.new(.sudoku, .beginner))
        let id = try XCTUnwrap(first.admittedSession?.puzzle.id)
        let before = try XCTUnwrap(first.confirmed)
        await first.gracefulRelease()
        XCTAssertFalse(first.mayMutate)
        XCTAssertNil(first.confirmed?.state.writer)
        await next.connect()
        XCTAssertTrue(next.mayMutate)
        XCTAssertGreaterThan(try XCTUnwrap(next.confirmed).state.writerEpoch, before.state.writerEpoch)
        XCTAssertEqual(next.confirmed?.state.snapshot, before.state.snapshot)
        next.resume(id: id)
        XCTAssertEqual(next.admittedSession?.puzzle.id, id)
    }

    @MainActor
    func testSecondWriterNeedsTakeoverAndFencesFirstBeforeAnyDebit() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = SoloTestCAS(try initialState())
        let first = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("first")), trustedDate: { [date] in date })
        let second = CanonicalSoloAuthority(scope: scope, deviceID: UUID(), storage: storage,
            journal: FileCanonicalJournal(file: dir.appendingPathComponent("second")), trustedDate: { [date] in date })

        await first.connect()
        await second.connect()
        XCTAssertEqual(second.phase, .occupied)
        XCTAssertFalse(second.mayMutate)
        await second.connect(takeover: true)
        XCTAssertTrue(second.mayMutate)

        do {
            try await first.start(.new(.sudoku, .beginner))
            XCTFail("A stale writer cannot debit or navigate into a new board")
        } catch {}
        XCTAssertEqual(first.phase, .blocked)
        XCTAssertNil(first.admittedSession)
        let loaded = await storage.load()
        let current = try XCTUnwrap(loaded)
        let value = try JSONDecoder().decode(SaveData.self, from: current.state.snapshot)
        XCTAssertEqual(value.tokens?.stored, 10)
        XCTAssertTrue(value.inProgress.isEmpty)
        XCTAssertTrue(current.state.receipts.isEmpty)
    }
}

/// Test transport intentionally reproduces revision-token CAS and post-commit network loss;
/// never reachable from a production app path.
private actor SoloTestCAS: CanonicalStorage {
    private var state: CanonicalState
    private var loseAcknowledgement = false
    init(_ state: CanonicalState) { self.state = state }
    func loseNextAcknowledgement() { loseAcknowledgement = true }
    func load() -> CanonicalRead? {
        CanonicalRead(state: state, versionToken: String(state.revision))
    }
    func compareAndSwap(expected: CanonicalRead?, replacing: CanonicalState) throws -> CanonicalRead {
        guard expected == load() else { throw CanonicalSyncError.staleRevision }
        try replacing.validateTransition(from: state)
        state = replacing
        if loseAcknowledgement {
            loseAcknowledgement = false
            throw CanonicalSyncError.ambiguousCommit
        }
        return CanonicalRead(state: state, versionToken: String(state.revision))
    }
}
