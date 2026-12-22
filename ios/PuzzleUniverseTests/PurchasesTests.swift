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
