import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

@MainActor
final class PurchasesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        suite = "PurchasesTests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func level(_ index: Int) -> PackLevelRef { PackLevelRef(packID: "lo-shu", index: index) }

    func testMockStoreOffersThreeEntitlementsAndThreeConsumables() async throws {
        let store = ProgressStore(defaults: defaults)
        let purchases = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await purchases.load()
        XCTAssertEqual(purchases.items.count, 6)
        for pack in PhotonPack.allCases {
            XCTAssertEqual(purchases.items[pack.productID]?.kind, .photons(pack))
            XCTAssertEqual(purchases.items[pack.productID]?.displayPrice, pack.mockPrice)
        }
        XCTAssertNil(purchases.item(forPack: "lo-shu"))
        for index in 0..<12 { XCTAssertEqual(purchases.policy(for: store).access(to: level(index)), .free) }
        XCTAssertTrue(purchases.policy(for: store).hintNeedsAd)
        await purchases.buy(try XCTUnwrap(purchases.plusMonthly))
        XCTAssertTrue(purchases.hasPlus)
        XCTAssertFalse(purchases.policy(for: store).hintNeedsAd)
        XCTAssertFalse(purchases.ownsOdyssey)
        let relaunched = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await relaunched.load()
        XCTAssertTrue(relaunched.hasPlus)
        await relaunched.resetTestPurchases()
        XCTAssertFalse(relaunched.hasPlus)
        XCTAssertTrue(relaunched.ownedPacks.isEmpty)
    }

    func testMockPacksRepeatAndCreditReserveExactlyOnce() async throws {
        let store = ProgressStore(defaults: defaults)
        let backend = TestStoreBackend(defaults: defaults)
        let purchases = Purchases(backend: backend, rules: .standard)
        await purchases.load()
        let first = await purchases.buyPhotons(.glimmer, store: store)
        XCTAssertEqual(first, .purchased)
        XCTAssertEqual(store.tokensNow.purchased, 50)
        XCTAssertEqual(store.tokensNow.stored, 10)
        let second = await purchases.buyPhotons(.glimmer, store: store)
        XCTAssertEqual(second, .purchased)
        XCTAssertEqual(store.tokensNow.purchased, 100)
        // Simulate process interruption after a pending local receipt but before credit.
        let pendingReceipt = await backend.purchaseMockPhotons(.flare, saveKey: store.saveKey)
        let receipt = try XCTUnwrap(pendingReceipt)
        let relaunched = ProgressStore(defaults: defaults)
        await purchases.recoverMockPhotons(in: relaunched)
        XCTAssertEqual(relaunched.tokensNow.purchased, 1100)
        XCTAssertTrue(relaunched.creditMockPhotons(receipt))
        XCTAssertEqual(relaunched.tokensNow.purchased, 1100, "duplicate receipt cannot credit again")
        XCTAssertTrue(relaunched.spendTokens(10))
        XCTAssertFalse(relaunched.spendTokens(1), "reserve can only be manually transferred")
        XCTAssertTrue(relaunched.refillFromReserve())
        XCTAssertEqual(relaunched.tokensNow.stored, 10)
        XCTAssertEqual(relaunched.tokensNow.purchased, 1090)
        relaunched.resetAll()
        XCTAssertEqual(relaunched.tokensNow.purchased, 1090, "ordinary progress reset preserves purchased reserve")
        XCTAssertTrue(relaunched.creditMockPhotons(receipt))
        XCTAssertEqual(relaunched.tokensNow.purchased, 1090)
        relaunched.setTokenPlan(.infinity)
        XCTAssertEqual(relaunched.tokensNow.plan, .infinity)
        XCTAssertTrue(relaunched.refillFromReserve())
        XCTAssertEqual(relaunched.tokensNow.stored, 30)
        XCTAssertEqual(relaunched.tokensNow.purchased, 1070)
        await purchases.resetTestPurchases(store: relaunched)
        XCTAssertEqual(relaunched.tokensNow.purchased, 0, "explicit mock reset clears mock reserve")
    }

    func testResetInvalidatesSuspendedReceiptRecovery() async throws {
        let store = ProgressStore(defaults: defaults)
        let backend = HeldPhotonBackend(receipt: MockPhotonReceipt(id: UUID(), pack: .glimmer, saveKey: store.saveKey))
        let purchases = Purchases(backend: backend, rules: .standard)
        let recovery = Task { await purchases.recoverMockPhotons(in: store) }
        await backend.waitForSnapshot()
        await purchases.resetTestPurchases(store: store)
        backend.releaseSnapshot()
        await recovery.value
        XCTAssertEqual(store.tokensNow.purchased, 0)
        XCTAssertFalse(store.hasCreditedMockPhoton(backend.receipt.id))
    }

    func testPendingReceiptDoesNotCreditWrongSave() async throws {
        let initial = ProgressStore(defaults: defaults)
        let backend = TestStoreBackend(defaults: defaults)
        let purchases = Purchases(backend: backend, rules: .standard)
        await purchases.load()
        let pending = await backend.purchaseMockPhotons(.beam, saveKey: initial.saveKey)
        let receipt = try XCTUnwrap(pending)
        initial.switchSave(to: ProgressStore.devSaveKey)
        XCTAssertFalse(initial.creditMockPhotons(receipt))
        await purchases.recoverMockPhotons(in: initial)
        XCTAssertEqual(initial.tokensNow.purchased, 0)
        initial.switchSave(to: ProgressStore.playerSaveKey)
        await purchases.recoverMockPhotons(in: initial)
        XCTAssertEqual(initial.tokensNow.purchased, 250)
    }

    func testMockAnnualCanExpireAndKeepsEternityUntilRefund() async throws {
        let backend = TestStoreBackend(defaults: defaults)
        let purchases = Purchases(backend: backend, rules: .standard)
        await purchases.load()
        await purchases.buy(try XCTUnwrap(purchases.plusYearly))
        XCTAssertTrue(purchases.hasPlus)
        XCTAssertTrue(purchases.ownsOdyssey)
        backend.expireMockAnnual()
        await purchases.refreshOwned()
        XCTAssertFalse(purchases.hasPlus)
        XCTAssertTrue(purchases.ownsOdyssey)
        let restored = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await restored.load()
        XCTAssertTrue(restored.ownsOdyssey)
        XCTAssertFalse(restored.hasPlus)
        backend.refundMockAnnual()
        await restored.refreshOwned()
        XCTAssertFalse(restored.ownsOdyssey)
    }

    func testOdysseyOpensEverySystemOnceBought() async throws {
        let store = ProgressStore(defaults: defaults)
        let purchases = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await purchases.load()
        let vesper = Expedition.systems[1]
        XCTAssertFalse(purchases.ownsOdyssey)
        XCTAssertEqual(purchases.policy(for: store).access(to: vesper), .locked(.odyssey))

        let odyssey = try XCTUnwrap(purchases.odyssey)
        XCTAssertEqual(odyssey.displayPrice, "$9.99")
        let outcome = await purchases.buy(odyssey)
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(purchases.ownsOdyssey)
        XCTAssertFalse(purchases.hasPlus, "Odyssey is not Infinity")
        XCTAssertTrue(purchases.ownedPacks.isEmpty)
        for system in Expedition.systems { XCTAssertTrue(purchases.policy(for: store).access(to: system).isPlayable) }
        let restored = await purchases.restoreAndDescribe()
        XCTAssertEqual(restored, "Your purchases are restored.")

        await purchases.resetTestPurchases()
        XCTAssertEqual(purchases.policy(for: store).access(to: vesper), .locked(.odyssey))
        // Infinity opens the systems too, without owning Odyssey.
        await purchases.buy(try XCTUnwrap(purchases.plusMonthly))
        XCTAssertFalse(purchases.ownsOdyssey)
        XCTAssertEqual(purchases.policy(for: store).access(to: vesper), .unlocked)
    }

    /// Players who were past Lumen before Odyssey existed keep their sites and their place.
    func testProgressInALockedSystemIsKept() throws {
        let store = ProgressStore(defaults: defaults)
        let free = AccessPolicy(rules: .standard, entitlements: .none)
        let owner = AccessPolicy(rules: .standard, entitlements: .init(ownsOdyssey: true))
        for index in 0..<3 { store.markPackLevelSolved(PackLevelRef(packID: Expedition.packID(for: .sudoku), index: index)) }
        let explored = PackLevelRef(packID: Expedition.packID(for: .takuzu), index: 0)
        store.markPackLevelSolved(explored)
        store.travel(to: .takuzu)

        XCTAssertEqual(store.expeditionLocation(policy: owner), .takuzu)
        XCTAssertEqual(Expedition.system(of: store.expeditionLocation(policy: free))?.id, "lumen", "the ship waits in Lumen")
        XCTAssertEqual(store.expeditionLocation(policy: owner), .takuzu, "and goes back once Odyssey is owned")
        XCTAssertTrue(store.hasStartedExpeditionSite(explored))
        XCTAssertFalse(store.hasStartedExpeditionSite(PackLevelRef(packID: explored.packID, index: 1)))
        XCTAssertEqual(store.expeditionSitesSolved, 4)
    }

    func testStreakKeysOpenOneLevelEach() throws {
        let store = ProgressStore(defaults: defaults)
        let start = DayKey(year: 2027, month: 1, day: 1)
        for offset in 0..<7 {
            let day = start.offset(by: offset)
            store.now = { day.date() }
            store.clearDailySet(day)
        }
        let today = start.offset(by: 6)
        let streak = store.streak(today: today)
        XCTAssertEqual(streak.current, 7)
        XCTAssertEqual(streak.freezes, 1)
        XCTAssertEqual(store.keysAvailable(today: today), 1)
        XCTAssertTrue(store.useKey(on: level(5), today: today))
        XCTAssertFalse(store.useKey(on: level(6), today: today))
        XCTAssertEqual(store.keysAvailable(today: today), 0)
        let policy = AccessPolicy(rules: .standard, entitlements: Entitlements(keyedLevels: store.keyedLevels))
        XCTAssertEqual(policy.access(to: level(5)), .free)
        XCTAssertEqual(policy.access(to: level(6)), .free)
    }

    func testMasteryAndPaidAttemptRemainAcrossRelaunch() throws {
        let store = ProgressStore(defaults: defaults)
        let t = Date(timeIntervalSince1970: 1_000_000)
        store.now = { t }
        XCTAssertEqual(store.prerequisite(for: .latinSquare, difficulty: .easy), .beginner)
        let puzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner, seed: 3)
        var session = GameSession(puzzle: puzzle)
        for i in 0..<puzzle.cellCount where puzzle.givens[i] == nil { session.set(i, to: puzzle.solution[i]) }
        store.recordSolve(session)
        XCTAssertNil(store.prerequisite(for: .latinSquare, difficulty: .easy))
        XCTAssertEqual(store.prerequisite(for: .latinSquare, difficulty: .medium), .easy)
        XCTAssertEqual(store.prerequisite(for: .sudoku, difficulty: .easy), .beginner)
        let fresh = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 4)
        XCTAssertTrue(store.spendTokens(1))
        store.preservePaidAttempt(GameSession(puzzle: fresh))
        store.recordAttempt("test-fixed")
        XCTAssertNil(store.gameToContinue, "paid unopened game does not displace Continue")
        XCTAssertEqual(store.unfinishedGames(of: .latinSquare).first?.puzzle, fresh)
        store.flush()
        let restored = ProgressStore(defaults: defaults)
        restored.now = { t }
        XCTAssertTrue(restored.hasAttempted("test-fixed"))
        XCTAssertEqual(restored.tokensNow.stored, 9)
        XCTAssertEqual(restored.unfinishedGames(of: .latinSquare).first?.puzzle, fresh)
        XCTAssertNil(restored.prerequisite(for: .latinSquare, difficulty: .easy))
    }

    func testCancelledGenerationDoesNotSpendAndBoardLocalCommitOnlyOnce() async throws {
        let store = ProgressStore(defaults: defaults)
        let route = GameRoute.new(.latinSquare, .beginner)
        var authorizations = 0
        let cancelled = GameModel(route: route, store: store, authorizeNewAttempt: { session in
            authorizations += 1
            guard store.spendTokens(1) else { return false }
            store.preservePaidAttempt(session)
            return true
        })
        let task = Task { await cancelled.load() }
        task.cancel()
        await task.value
        XCTAssertEqual(authorizations, 0)
        XCTAssertEqual(store.tokensNow.stored, 10)
        XCTAssertNil(cancelled.session)
        let active = GameModel(route: .new(.latinSquare, .beginner), store: store, authorizeNewAttempt: { session in
            authorizations += 1
            guard store.spendTokens(1) else { return false }
            store.preservePaidAttempt(session)
            return true
        })
        await active.load()
        await active.load()
        XCTAssertEqual(authorizations, 1)
        XCTAssertEqual(store.tokensNow.stored, 9)
        let game = try XCTUnwrap(active.session)
        XCTAssertEqual(store.savedSession(id: game.puzzle.id), game)
        active.stop(); cancelled.stop()
    }

    func testPaidUnplayedBoardsNeverEvictEachOther() throws {
        let store = ProgressStore(defaults: defaults)
        let first = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner, seed: 700)
        store.preservePaidAttempt(GameSession(puzzle: first))
        for seed in UInt64(701)...713 {
            let puzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner, seed: seed)
            store.preservePaidAttempt(GameSession(puzzle: puzzle))
        }
        store.flush()
        let restored = ProgressStore(defaults: defaults)
        XCTAssertNotNil(restored.savedSession(id: first.id))
        XCTAssertEqual(restored.unfinishedGames(of: .latinSquare).count, 14)
        XCTAssertTrue(restored.unfinishedGames(of: .latinSquare).contains { $0.puzzle.id == first.id })
    }

    func testLegacyHardAttemptSurvivesPaidHistoryGrowth() throws {
        let legacyPuzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .hard, seed: 501)
        var legacy = SaveData()
        legacy.inProgress = [legacyPuzzle.id: GameSession(puzzle: legacyPuzzle)]
        legacy.recentIDs = [legacyPuzzle.id]
        defaults.set(try JSONEncoder().encode(legacy), forKey: ProgressStore.playerSaveKey)
        let store = ProgressStore(defaults: defaults)
        for seed in UInt64(600)...612 {
            let p = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner, seed: seed)
            store.preservePaidAttempt(GameSession(puzzle: p))
        }
        store.flush()
        let restored = ProgressStore(defaults: defaults)
        XCTAssertNotNil(restored.savedSession(id: legacyPuzzle.id))
    }

    func testPublicPurchaseBackendIsDisabled() async throws {
        let purchases = Purchases(backend: DisabledPurchaseBackend(), rules: .standard)
        await purchases.load()
        XCTAssertTrue(purchases.hasLoaded)
        XCTAssertFalse(purchases.isTestStore)
        XCTAssertTrue(purchases.items.isEmpty)
        XCTAssertFalse(purchases.hasPlus)
        XCTAssertFalse(purchases.ownsOdyssey)
        let restoreMessage = await purchases.restore()
        XCTAssertNotNil(restoreMessage)
    }

    func testLateSolveOutsideTheWindowDoesNotRepairTheStreak() throws {
        let store = ProgressStore(defaults: defaults)
        let day = DayKey(year: 2027, month: 2, day: 1)
        store.now = { day.offset(by: 7).date() }
        store.clearDailySet(day)
        XCTAssertTrue(store.dailyCleared(day, tier: DailyChallenge.tiers[0]))
        XCTAssertEqual(store.streak(today: day.offset(by: 7)).stars, [])
    }
}

@MainActor
final class LooksAndStatsTests: XCTestCase {
    func testSkiesFollowMilestonesAndPlus() {
        let free = AccessPolicy(rules: .standard, entitlements: .init())
        let plus = AccessPolicy(rules: .standard, entitlements: .init(hasPlus: true))
        XCTAssertEqual(Sky.named(nil), .cosmos)
        XCTAssertEqual(Sky.named("no-such-sky"), .cosmos)
        let dawn = Sky.named("dawn"), ember = Sky.named("ember")
        XCTAssertFalse(dawn.isAvailable(milestonesReached: [], policy: plus), "streak skies are earned, never bought")
        XCTAssertTrue(dawn.isAvailable(milestonesReached: [7], policy: free))
        XCTAssertFalse(ember.isAvailable(milestonesReached: [7, 30, 100, 365], policy: free))
        XCTAssertTrue(ember.isAvailable(milestonesReached: [], policy: plus))
        XCTAssertTrue(Sky.cosmos.isAvailable(milestonesReached: [], policy: free))
        XCTAssertEqual(Set(Sky.all.map(\.id)).count, Sky.all.count)
        // Every sky the rules sell exists, and none of them is a streak sky.
        for id in StoreRules.standardPlusSkies {
            XCTAssertEqual(Sky.named(id).id, id)
            XCTAssertTrue(Sky.named(id).isInPlus(free))
        }
        // A lapsed Plus sky shows Cosmos; an earned sky stays after the streak breaks.
        XCTAssertEqual(Sky.shown("ember", milestonesReached: [], policy: free), .cosmos)
        XCTAssertEqual(Sky.shown("dawn", milestonesReached: [7], policy: free).id, "dawn")
        // The rules can move a sky out of Plus without an app release.
        var rules = StoreRules.standard
        rules.plusSkies = []
        XCTAssertTrue(ember.isAvailable(milestonesReached: [], policy: AccessPolicy(rules: rules, entitlements: .init())))
    }

    func testSolvesAreCountedByDifficulty() throws {
        let suite = "LooksAndStatsTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProgressStore(defaults: defaults)
        for (seed, hinted) in [(UInt64(1), false), (2, true)] {
            let puzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .medium, seed: seed)
            var session = GameSession(puzzle: puzzle)
            // A hint only counts while the puzzle is unsolved.
            if hinted { session.recordHint() }
            for i in 0..<puzzle.cellCount where puzzle.givens[i] == nil { session.set(i, to: puzzle.solution[i]) }
            session.elapsed = 60
            store.recordSolve(session)
        }
        let level = try XCTUnwrap(store.stats(for: .latinSquare).byDifficulty?[.medium])
        XCTAssertEqual(level.solved, 2)
        XCTAssertEqual(level.unaided, 1)
        XCTAssertEqual(level.averageTime, 60)
        XCTAssertEqual(level.unaidedShare, 0.5)
    }
}

@MainActor
private final class HeldPhotonBackend: PurchaseBackend {
    let isTestStore = true
    let receipt: MockPhotonReceipt
    private var snapshot: CheckedContinuation<[MockPhotonReceipt], Never>?
    private var ready: CheckedContinuation<Void, Never>?
    init(receipt: MockPhotonReceipt) { self.receipt = receipt }
    func loadItems(_ ids: [String], kinds: [String: StoreItem.Kind]) async -> [StoreItem] { [] }
    func ownedProductIDs() async -> Set<String> { [] }
    func purchase(_ item: StoreItem) async -> PurchaseOutcome { .cancelled }
    func restore() async -> String? { nil }
    func observeUpdates(_ changed: @escaping @MainActor () async -> Void) {}
    func pendingMockPhotons() async -> [MockPhotonReceipt] {
        await withCheckedContinuation { continuation in
            snapshot = continuation
            ready?.resume()
            ready = nil
        }
    }
    func waitForSnapshot() async {
        if snapshot != nil { return }
        await withCheckedContinuation { ready = $0 }
    }
    func releaseSnapshot() {
        snapshot?.resume(returning: [receipt])
        snapshot = nil
    }
}
