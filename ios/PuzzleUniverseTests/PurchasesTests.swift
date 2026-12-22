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

    func testTestStoreSellsPacksAndPlus() async throws {
        let store = ProgressStore(defaults: defaults)
        let purchases = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await purchases.load()
        XCTAssertEqual(purchases.policy(for: store).access(to: level(2)), .free)
        XCTAssertEqual(purchases.policy(for: store).access(to: level(3)), .locked(.pack("lo-shu")))
        XCTAssertTrue(purchases.policy(for: store).hintNeedsAd)

        let pack = try XCTUnwrap(purchases.item(forPack: "lo-shu"))
        XCTAssertEqual(pack.displayPrice, "$0.99")
        let outcome = await purchases.buy(pack)
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(purchases.policy(for: store).access(to: level(11)), .unlocked)
        XCTAssertEqual(purchases.policy(for: store).access(to: PackLevelRef(packID: "choi-squares", index: 3)),
                       .locked(.pack("choi-squares")))

        await purchases.buy(try XCTUnwrap(purchases.plusYearly))
        XCTAssertTrue(purchases.hasPlus)
        XCTAssertFalse(purchases.policy(for: store).hintNeedsAd)
        XCTAssertEqual(purchases.policy(for: store).access(to: PackLevelRef(packID: "choi-squares", index: 3)), .unlocked)

        // Purchases survive a relaunch, and a reset clears them.
        let relaunched = Purchases(backend: TestStoreBackend(defaults: defaults), rules: .standard)
        await relaunched.load()
        XCTAssertTrue(relaunched.hasPlus)
        await relaunched.resetTestPurchases()
        XCTAssertFalse(relaunched.hasPlus)
        XCTAssertTrue(relaunched.ownedPacks.isEmpty)
    }

    func testStreakKeysOpenOneLevelEach() throws {
        let store = ProgressStore(defaults: defaults)
        let start = DayKey(year: 2027, month: 1, day: 1)
        for offset in 0..<7 {
            let day = start.offset(by: offset)
            store.now = { day.date() }
            let puzzle = DailyChallenge.puzzle(for: .latinSquare, day: day)
            var session = GameSession(puzzle: puzzle, dailyDay: day)
            for i in 0..<puzzle.cellCount where puzzle.givens[i] == nil { session.set(i, to: puzzle.solution[i]) }
            store.recordSolve(session)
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
        XCTAssertEqual(policy.access(to: level(5)), .unlocked)
        XCTAssertEqual(policy.access(to: level(6)), .locked(.pack("lo-shu")))
    }

    func testLateSolveOutsideTheWindowDoesNotRepairTheStreak() throws {
        let store = ProgressStore(defaults: defaults)
        let day = DayKey(year: 2027, month: 2, day: 1)
        store.now = { day.offset(by: 7).date() }
        let puzzle = DailyChallenge.puzzle(for: .latinSquare, day: day)
        var session = GameSession(puzzle: puzzle, dailyDay: day)
        for i in 0..<puzzle.cellCount where puzzle.givens[i] == nil { session.set(i, to: puzzle.solution[i]) }
        store.recordSolve(session)
        XCTAssertEqual(store.dailyCompleted(day), [.latinSquare])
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
            // A hint only counts while the puzzle is unsolved, so open it before the last entry.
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
