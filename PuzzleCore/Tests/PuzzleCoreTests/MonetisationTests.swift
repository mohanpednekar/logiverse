import XCTest
@testable import PuzzleCore

final class MonetisationTests: XCTestCase {
    private let rules = StoreRules.standard
    private func day(_ m: Int, _ d: Int, _ y: Int = 2026) -> DayKey { DayKey(year: y, month: m, day: d) }

    func testBundledRulesMatchTheAgreedSplit() {
        XCTAssertEqual(StoreRules.bundled, StoreRules.standard)
        XCTAssertEqual(StoreRules.bundled.freeArchiveDays, 7)
        XCTAssertEqual(StoreRules.bundled.freeLevelsPerPack, 3)
    }

    func testDecodeIgnoresUnknownDifficultiesAndRejectsNegatives() throws {
        func json(_ change: (inout [String: Any]) -> Void) throws -> Data {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any])
            change(&object)
            return try JSONSerialization.data(withJSONObject: object)
        }
        let newer = try StoreRules.decode(json { $0["plusDifficulties"] = ["expert", "grandmaster"]; $0["note"] = "extra keys load" })
        XCTAssertFalse(newer.needsPlus(.hard))
        XCTAssertThrowsError(try StoreRules.decode(json { $0["freeArchiveDays"] = 0 }))
    }

    func testSkiesAndStatsFollowTheRules() throws {
        let free = AccessPolicy(rules: rules, entitlements: .init())
        let plus = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        XCTAssertEqual(free.access(to: .sky("ember")), .locked(.feature(.sky("ember"))))
        XCTAssertEqual(plus.access(to: .sky("ember")), .unlocked)
        XCTAssertEqual(free.access(to: .sky("cosmos")), .free)
        XCTAssertEqual(free.access(to: .deepStats), .locked(.feature(.deepStats)))
        XCTAssertEqual(plus.access(to: .deepStats), .unlocked)

        // The rules file can move them without an app release, and an older file without the
        // keys keeps the standard split.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any])
        object["plusSkies"] = ["eclipse"]
        object["plusStats"] = false
        let moved = try StoreRules.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(moved.needsPlus(.sky("ember")))
        XCTAssertTrue(moved.needsPlus(.sky("eclipse")))
        XCTAssertFalse(moved.needsPlus(.deepStats))
        object.removeValue(forKey: "plusSkies")
        object.removeValue(forKey: "plusStats")
        let older = try StoreRules.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(older.needsPlus(.sky("ember")))
        XCTAssertTrue(older.needsPlus(.deepStats))
    }

    func testEveryPackHasAValidRoundTrippingProductID() {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._")
        for pack in PackCatalog.bundled.packs {
            let product = rules.productID(forPack: pack.id)
            XCTAssertTrue(product.allSatisfy { allowed.contains($0) }, product)
            XCTAssertEqual(rules.packID(forProduct: product), pack.id)
        }
        XCTAssertNil(rules.packID(forProduct: rules.products.plusMonthly))
    }

    func testEveryWorldCollectionIsFreeRegardlessOfEntitlement() {
        let plans: [Entitlements] = [.none, .init(ownsOdyssey: true), .init(hasPlus: true),
                                    .init(ownedPacks: ["lo-shu"])]
        for entitlements in plans {
            let policy = AccessPolicy(rules: rules, entitlements: entitlements)
            for pack in PackCatalog.bundled.packs {
                for level in pack.levels { XCTAssertEqual(policy.access(to: level.ref), .free) }
                if let generated = PackCatalog.bundled.collection(baseID: pack.id, cycle: 1) {
                    for level in generated.levels { XCTAssertEqual(policy.access(to: level.ref), .free) }
                }
            }
            XCTAssertEqual(policy.access(to: PackLevelRef(packID: "unknown", index: 0)), .locked(.unavailable))
        }
    }

    // MARK: Odyssey

    func testLumenIsFreeAndEveryOtherSystemIsInOdyssey() {
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let odyssey = AccessPolicy(rules: rules, entitlements: .init(ownsOdyssey: true))
        let infinity = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        for system in Expedition.systems {
            let isLumen = system.id == "lumen"
            XCTAssertEqual(free.access(to: system), isLumen ? .free : .locked(.odyssey), system.id)
            XCTAssertEqual(odyssey.access(to: system), isLumen ? .free : .unlocked, system.id)
            XCTAssertEqual(infinity.access(to: system), isLumen ? .free : .unlocked, "Infinity includes Odyssey")
        }
        // A system added later is in Odyssey without touching the rules.
        let added = Expedition.StarSystem(id: "new-star", name: "New", blurb: "", kinds: [], center: .init(x: 0, y: 0))
        XCTAssertEqual(free.access(to: added), .locked(.odyssey))
        XCTAssertEqual(odyssey.access(to: added), .unlocked)
        // Packs don't open systems, and Odyssey opens nothing else.
        let packs = AccessPolicy(rules: rules, entitlements: .init(ownedPacks: Set(PackCatalog.bundled.packs.map(\.id))))
        XCTAssertEqual(packs.access(to: Expedition.systems[1]), .locked(.odyssey))
        XCTAssertEqual(odyssey.access(to: Difficulty.hard), .free)
        XCTAssertEqual(odyssey.access(to: PackLevelRef(packID: "lo-shu", index: 5)), .free)
        XCTAssertTrue(odyssey.hintNeedsAd)
    }

    func testSitesKeepTheirDifficultyGateAndStartedOnesStayOpen() throws {
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let odyssey = AccessPolicy(rules: rules, entitlements: .init(ownsOdyssey: true))
        let infinity = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        let vesper = try XCTUnwrap(Expedition.pack(for: .takuzu)), lumen = try XCTUnwrap(Expedition.pack(for: .sudoku))
        for site in vesper.levels {
            XCTAssertEqual(free.access(toSite: site, started: false), .locked(.odyssey))
            // The last site is Galactic, which Odyssey doesn't include.
            XCTAssertEqual(odyssey.access(toSite: site, started: false), .free)
            XCTAssertEqual(infinity.access(toSite: site, started: false), .free)
            // Progress from before Odyssey is kept.
            XCTAssertEqual(free.access(toSite: site, started: true), .free)
        }
        XCTAssertEqual(free.access(toSite: lumen.levels[0], started: false), .free)
        XCTAssertEqual(free.access(toSite: lumen.levels[4], started: false), .free)
    }

    func testGeneratedSiteAccessUsesItsOwnSystem() throws {
        var moved = rules
        moved.freeSystems = ["lumen", "vesper"]
        let policy = AccessPolicy(rules: moved, entitlements: .none)
        let cosmos = ExpeditionCosmos(id: .weekly(containing: day(12, 21)))
        for system in cosmos.systems {
            for kind in system.kinds {
                let pack = try XCTUnwrap(cosmos.pack(for: kind))
                let freeSystem = ["lumen", "vesper"].contains(system.id)
                XCTAssertEqual(policy.access(toSite: pack.levels[0], started: false),
                               freeSystem ? .free : .locked(.odyssey))
                XCTAssertEqual(policy.access(toSite: pack.levels[4], started: false),
                               freeSystem ? .free : .locked(.odyssey))
                XCTAssertEqual(policy.access(toSite: pack.levels[0], started: true), .free)
            }
        }
    }

    func testTheOdysseySplitCanMoveAndOlderFilesKeepIt() throws {
        XCTAssertNil(rules.packID(forProduct: rules.odysseyProductID), "Odyssey isn't a pack")
        XCTAssertFalse(rules.plusProductIDs.contains(rules.odysseyProductID))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(rules)) as? [String: Any])
        object["freeSystems"] = ["lumen", "vesper"]
        let moved = try StoreRules.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(moved.needsOdyssey(Expedition.systems[1]))
        XCTAssertTrue(moved.needsOdyssey(Expedition.systems[2]))
        // A rules file from before Odyssey has neither key.
        object.removeValue(forKey: "freeSystems")
        var products = try XCTUnwrap(object["products"] as? [String: Any])
        products.removeValue(forKey: "odyssey")
        object["products"] = products
        let older = try StoreRules.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(older.odysseyProductID, rules.odysseyProductID)
        XCTAssertFalse(older.needsOdyssey(Expedition.systems[0]))
        XCTAssertTrue(older.needsOdyssey(Expedition.systems[1]))
    }

    func testDailyArchiveFreeWindowAndLaunchDay() {
        let today = day(12, 31)
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let plus = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        XCTAssertEqual(free.access(toDaily: today, today: today), .free)
        XCTAssertEqual(free.access(toDaily: day(12, 25), today: today), .free)       // 6 days ago
        XCTAssertEqual(free.access(toDaily: day(12, 24), today: today), .locked(.archive)) // 7 days ago
        XCTAssertEqual(plus.access(toDaily: day(12, 24), today: today), .unlocked)
        XCTAssertEqual(AccessPolicy(rules: rules, entitlements: .init(ownsOdyssey: true)).access(toDaily: day(12, 24), today: today), .unlocked)
        XCTAssertEqual(plus.access(toDaily: day(12, 21), today: today), .unlocked)  // launch day
        XCTAssertEqual(plus.access(toDaily: day(12, 20), today: today), .locked(.unavailable))
        XCTAssertEqual(plus.access(toDaily: day(1, 1, 2027), today: today), .locked(.unavailable))
        XCTAssertEqual(free.archiveDays(today: today).count, 11)
        XCTAssertEqual(free.archiveDays(today: today).first, today)
        XCTAssertEqual(free.archiveDays(today: today).last, rules.launchDay)
        XCTAssertEqual(free.archiveDays(today: day(12, 1)), [])
        // Today is always free, even before launch.
        XCTAssertEqual(free.access(toDaily: day(12, 1), today: day(12, 1)), .free)
    }

    func testAllDifficultiesAvailableAndInfinitySkipsAds() {
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let plus = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        // Lunar, Solar and Stellar are free; Galactic and Cosmic are in Plus.
        for difficulty in Difficulty.allCases where difficulty <= .medium { XCTAssertEqual(free.access(to: difficulty), .free) }
        for difficulty in [Difficulty.hard, .expert] {
            XCTAssertEqual(free.access(to: difficulty), .free)
            XCTAssertEqual(plus.access(to: difficulty), .free)
        }
        XCTAssertTrue(free.hintNeedsAd)
        XCTAssertFalse(AccessPolicy(rules: rules, entitlements: .init(hasPlus: true)).hintNeedsAd)
    }

    func testDayNumbersRoundTrip() {
        XCTAssertEqual(DayKey(year: 1970, month: 1, day: 1).dayNumber, 0)
        XCTAssertEqual(day(1, 1, 2027).dayNumber - day(12, 31).dayNumber, 1)
        XCTAssertEqual(day(3, 1, 2024).dayNumber - DayKey(year: 2024, month: 2, day: 28).dayNumber, 2)
        for n in stride(from: -800_000, through: 800_000, by: 997) {
            XCTAssertEqual(DayKey(dayNumber: n).dayNumber, n)
        }
        XCTAssertEqual(day(12, 21).offset(by: 11), day(1, 1, 2027))
        XCTAssertEqual(day(12, 21).days(to: day(12, 14)), -7)
    }

    func testDailiesUseTheirDaysGeneratorVersion() {
        XCTAssertEqual(DailyChallenge.generatorVersion(on: day(12, 21)), PuzzleGenerator.currentVersion)
        XCTAssertEqual(DailyChallenge.generatorVersion(on: DayKey(year: 2020, month: 1, day: 1)), 1)
    }
}

final class StreakTests: XCTestCase {
    private let start = DayKey(year: 2027, month: 1, day: 1)

    /// Solves on the given day offsets from `start`, each solved on its own day.
    private func solves(_ offsets: [Int], late: [Int: Int] = [:]) -> [DayKey: DayKey] {
        var result: [DayKey: DayKey] = [:]
        for offset in offsets {
            let day = start.offset(by: offset)
            result[day] = day.offset(by: late[offset] ?? 0)
        }
        return result
    }

    private func summary(_ s: [DayKey: DayKey], today offset: Int) -> StreakSummary {
        Streak.summary(solves: s, today: start.offset(by: offset))
    }

    func testEmptyAndToday() {
        let none = summary([:], today: 0)
        XCTAssertEqual(none.current, 0)
        XCTAssertEqual(none.freezeSlots, 1)
        XCTAssertFalse(none.todayDone)
        let one = summary(solves([0]), today: 0)
        XCTAssertEqual(one.current, 1)
        XCTAssertTrue(one.todayDone)
        // Today unsolved doesn't break yesterday's streak.
        XCTAssertEqual(summary(solves([0]), today: 1).current, 1)
    }

    func testNothingBeforeLaunchIsRepairable() {
        let launch = StoreRules.standard.launchDay
        let s = Streak.summary(solves: [:], today: launch.offset(by: 2), earliest: launch)
        XCTAssertEqual(s.repairable, [launch.offset(by: 1), launch])
    }

    func testMissedDayWithoutFreezeBreaks() {
        let s = summary(solves([0, 1, 3]), today: 3)
        XCTAssertEqual(s.current, 1)
        XCTAssertEqual(s.best, 2)
        XCTAssertEqual(s.stars.count, 3)
        XCTAssertEqual(s.repairable, [start.offset(by: 2)] + (4...6).map { start.offset(by: 3 - $0) })
    }

    func testSevenDaysEarnFreezeKeyMilestoneAndSlot() {
        let s = summary(solves(Array(0..<7)), today: 6)
        XCTAssertEqual(s.current, 7)
        XCTAssertEqual(s.freezes, 1)
        XCTAssertEqual(s.keysEarned, 1)
        XCTAssertEqual(s.milestonesReached, [7])
        XCTAssertEqual(s.freezeSlots, 2)
    }

    func testFreezeCoversAMissedDay() {
        let s = summary(solves(Array(0..<7) + [8]), today: 8)
        XCTAssertEqual(s.current, 8)
        XCTAssertEqual(s.freezes, 0)
        XCTAssertEqual(s.frozenDays, [start.offset(by: 7)])
    }

    func testRepairInsideWindowRestoresStreakAndFreeze() {
        // Day 7's daily solved on day 13 (6 days late): it counts, and the freeze stays.
        let repaired = summary(solves(Array(0..<13), late: [7: 6]), today: 13)
        XCTAssertEqual(repaired.frozenDays, [])
        XCTAssertEqual(repaired.current, 13)
        XCTAssertEqual(repaired.freezes, 1)
        // Solved 7 days late is outside the window: it doesn't count, so Plus's longer archive
        // gives no streak advantage.
        let late = summary(solves(Array(0..<13), late: [7: 7]), today: 14)
        XCTAssertEqual(late.frozenDays, [start.offset(by: 7)])
        XCTAssertFalse(late.stars.contains(start.offset(by: 7)))
    }

    func testFreezesCapAtSlotsAndSlotsGrowWithMilestones() {
        let s = summary(solves(Array(0..<100)), today: 99)
        XCTAssertEqual(s.milestonesReached, [7, 30, 100])
        XCTAssertEqual(s.freezeSlots, 4)
        // 14 freezes earned in 100 days, capped by the 3 slots held when the last one came.
        XCTAssertEqual(s.freezes, 3)
        XCTAssertEqual(s.keysEarned, 14)
        let year = summary(solves(Array(0..<365)), today: 364)
        XCTAssertEqual(year.freezeSlots, 5)
    }

    func testSlotsStayAfterABreak() {
        let s = summary(solves(Array(0..<7) + Array(20..<22)), today: 21)
        XCTAssertEqual(s.current, 2)
        XCTAssertEqual(s.freezeSlots, 2)
        // A freeze held day 7, day 8 broke the run.
        XCTAssertEqual(s.best, 7)
    }
}

final class TokenBankTests: XCTestCase {
    func testLeagueBonusExtendsSpendableCoreAndRetainsExcess() throws {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let start = TokenBank(stored: 9, since: t, purchased: 50, leagueBonus: 10)
        XCTAssertEqual(start.capacity, 20)
        let full = start.settled(at: t.addingTimeInterval(11 * 3600))
        XCTAssertEqual(full.stored, 20)
        XCTAssertEqual(full.reserve, 50)
        XCTAssertNil(full.nextRefill(at: t.addingTimeInterval(11 * 3600)))
        let withoutLeague = full.changingLeagueBonus(to: 0, at: t.addingTimeInterval(11 * 3600))
        XCTAssertEqual(withoutLeague.capacity, 10)
        XCTAssertEqual(withoutLeague.stored, 20, "dropout retains excess directly spendable")
        XCTAssertNil(withoutLeague.nextRefill(at: withoutLeague.since))
        let spent = try XCTUnwrap(withoutLeague.spending(20, at: withoutLeague.since))
        XCTAssertEqual(spent.stored, 0)
        XCTAssertNil(spent.spending(1, at: spent.since), "Vault is never spent automatically")
        XCTAssertFalse(spent.canOfferAd(for: 1, at: spent.since))
        let refill = try XCTUnwrap(spent.refillingFromReserve(at: spent.since))
        XCTAssertEqual(refill.stored, 10)
        XCTAssertEqual(refill.purchased, 40)
    }

    func testWeeklyAwardGoesToVaultAndOfflineCapacityChangesApplyAtBoundary() throws {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let base = TokenBank(stored: 10, since: t, leagueBonus: 10)
        let boundary = t.addingTimeInterval(20 * 3600)
        let promoted = base.changingLeagueBonus(to: 20, at: boundary).addingLeagueReward(40, at: boundary)
        XCTAssertEqual(promoted.stored, 20, "new league does not instantly grant Core Photons")
        XCTAssertEqual(promoted.earned, 40)
        XCTAssertEqual(promoted.capacity, 30)
        let dropped = promoted.changingLeagueBonus(to: 0, at: boundary).settled(at: boundary.addingTimeInterval(100 * 3600))
        XCTAssertEqual(dropped.stored, 20, "over-cap Core survives without extra refills")
        XCTAssertEqual(dropped.reserve, 40, "Vault is untouched")
        let infinity = TokenBank(stored: 30, since: t, plan: .infinity, leagueBonus: 20)
        XCTAssertEqual(infinity.settled(at: t.addingTimeInterval(1200 * 5)).stored, 35)
        let paid = TokenBank(stored: 0, since: t, purchased: 50, earned: 8, leagueBonus: 10)
        let refill = try XCTUnwrap(paid.refillingFromReserve(at: t))
        XCTAssertEqual(refill.stored, 20)
        XCTAssertEqual(refill.earned, 0)
        XCTAssertEqual(refill.purchased, 38)
    }

    func testCoreCapacityIncreaseNeverClampsLegacyPaidVault() throws {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let legacyPaid = Int.max - 30
        let bank = TokenBank(stored: 10, since: t, purchased: legacyPaid)
        let upgraded = bank.changingLeagueBonus(to: 100, at: t).settled(at: t.addingTimeInterval(3600 * 100))
        XCTAssertEqual(upgraded.purchased, legacyPaid)
        XCTAssertEqual(upgraded.stored, 110)
        XCTAssertEqual(upgraded.total, Int.max)
        XCTAssertNil(upgraded.addingPurchased(31, at: t))
    }

    func testPurchasedPhotonsAreASeparateManualReserve() throws {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let full = try XCTUnwrap(TokenBank(since: t).addingPurchased(1_000, at: t))
        XCTAssertEqual(full.stored, 10)
        XCTAssertEqual(full.purchased, 1_000)
        XCTAssertEqual(full.available(at: t), 10)
        XCTAssertEqual(full.total, 1_010)
        XCTAssertNil(full.refillingFromReserve(at: t), "full active bank never consumes reserve")
        let empty = try XCTUnwrap(full.spending(10, at: t))
        XCTAssertEqual(empty.purchased, 1_000)
        XCTAssertNil(empty.spending(at: t), "reserve is never spent automatically")
        XCTAssertFalse(empty.canOfferAd(for: 1, at: t), "manual refill replaces the ad")
        let refill = try XCTUnwrap(empty.refillingFromReserve(at: t))
        XCTAssertEqual(refill.stored, 10)
        XCTAssertEqual(refill.purchased, 990)
        let upgraded = refill.changingPlan(to: .infinity, at: t)
        let infinity = try XCTUnwrap(upgraded.refillingFromReserve(at: t))
        XCTAssertEqual(infinity.stored, 30)
        XCTAssertEqual(infinity.purchased, 970)
        let expired = infinity.changingPlan(to: .standard, at: t)
        XCTAssertNil(expired.refillingFromReserve(at: t))
        XCTAssertEqual(expired.settled(at: t.addingTimeInterval(86400 * 365)).purchased, 970)
    }

    func testAdOnlyWhenCombinedBalanceCannotCoverCost() throws {
        let t = Date(timeIntervalSince1970: 1_000_000)
        let partial = TokenBank(stored: 1, since: t, purchased: 1)
        XCTAssertFalse(partial.canOfferAd(for: 2, at: t))
        XCTAssertTrue(partial.canOfferAd(for: 3, at: t))
        let refill = try XCTUnwrap(partial.refillingFromReserve(at: t))
        XCTAssertEqual(refill.stored, 2)
        XCTAssertEqual(refill.purchased, 0)
        XCTAssertTrue(refill.canOfferAd(for: 3, at: t))
        let infinity = TokenBank(stored: 0, since: t, plan: .infinity)
        XCTAssertFalse(infinity.canOfferAd(for: 1, at: t))
        XCTAssertNil(infinity.refillingFromReserve(at: t))
    }

    func testPlanTransitionPreservesExcessAndUsesNewInterval() throws {
        let t = Date(timeIntervalSince1970: 100000)
        let initial = TokenBank(stored: 9, since: t)
        let plus = initial.changingPlan(to: .infinity, at: t.addingTimeInterval(3600))
        XCTAssertEqual(plus.stored, 10)
        XCTAssertEqual(plus.available(at: t.addingTimeInterval(4800)), 11)
        let full = plus.settled(at: t.addingTimeInterval(3600 + 20*1200))
        XCTAssertEqual(full.stored, 30)
        let downgraded = full.changingPlan(to: .standard, at: full.since)
        XCTAssertEqual(downgraded.stored, 30)
        XCTAssertEqual(downgraded.addingAdTokens(at: full.since).stored, 30)
        XCTAssertNil(downgraded.nextRefill(at: full.since))
        let spent = try XCTUnwrap(downgraded.spending(21, at: full.since))
        XCTAssertEqual(spent.stored, 9)
        XCTAssertEqual(spent.available(at: full.since.addingTimeInterval(3599)), 9)
        XCTAssertEqual(spent.available(at: full.since.addingTimeInterval(3600)), 10)
    }
    func testPaidDailyHeadStartDoesNotChangeAttemptCosts() {
        let free = AccessPolicy(entitlements: .none)
        let eternity = AccessPolicy(entitlements: .init(ownsOdyssey: true))
        let infinity = AccessPolicy(entitlements: .init(hasPlus: true))
        XCTAssertTrue(free.dailyPreclearedTiers.isEmpty)
        XCTAssertEqual(eternity.dailyPreclearedTiers, [.beginner])
        XCTAssertEqual(infinity.dailyPreclearedTiers, [.beginner, .easy])
        XCTAssertEqual(eternity.attemptCost(.beginner), 0)
        XCTAssertEqual(infinity.attemptCost(.easy), 0)
    }

    func testCostMatrix() {
        let plans: [Entitlements] = [.none, .init(ownsOdyssey: true), .init(hasPlus: true)]
        let costs = [[1,1,1,2,3],[0,1,1,1,1],[0,0,0,1,1]]
        for (p,row) in zip(plans,costs) {
            let policy = AccessPolicy(entitlements: p)
            XCTAssertEqual(Difficulty.allCases.map { policy.attemptCost($0) }, row)
            XCTAssertEqual(Difficulty.allCases.map { policy.attemptCost($0, retry: true) }, row.map { min($0,1) })
        }
    }
    func testOldTokenBankDecodesWithoutPlan() throws {
        let old = Data("{\"stored\":9,\"since\":0}".utf8)
        let bank = try JSONDecoder().decode(TokenBank.self, from: old)
        XCTAssertEqual(bank.plan, .standard)
        XCTAssertEqual(bank.stored, 9)
        XCTAssertEqual(bank.purchased, 0)
        XCTAssertEqual(try JSONDecoder().decode(TokenBank.self, from: JSONEncoder().encode(bank)).stored, 9)
    }

    func testTenChargesRefillOneAnHour() throws {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var bank = TokenBank(since: t0)
        XCTAssertEqual(bank.available(at: t0), 10)
        XCTAssertNil(bank.nextRefill(at: t0))
        for i in 0..<10 { bank = try XCTUnwrap(bank.spending(at: t0.addingTimeInterval(Double(i)))) }
        XCTAssertEqual(bank.available(at: t0.addingTimeInterval(60)), 0)
        XCTAssertNil(bank.spending(at: t0.addingTimeInterval(60)), "an empty bank can't pay")
        // The refill clock started with the first charge used, at t0.
        XCTAssertEqual(bank.nextRefill(at: t0.addingTimeInterval(60)), t0.addingTimeInterval(3600))
        XCTAssertEqual(bank.available(at: t0.addingTimeInterval(3600)), 1)
        XCTAssertEqual(bank.available(at: t0.addingTimeInterval(3 * 3600 + 5)), 3)
        XCTAssertEqual(bank.nextRefill(at: t0.addingTimeInterval(3 * 3600 + 5)), t0.addingTimeInterval(4 * 3600))
        // It never holds more than ten.
        XCTAssertEqual(bank.available(at: t0.addingTimeInterval(100 * 3600)), 10)
        XCTAssertNil(bank.nextRefill(at: t0.addingTimeInterval(100 * 3600)))
    }

    func testUsingOneMidRefillKeepsTheClock() throws {
        let t0 = Date(timeIntervalSince1970: 2_000_000)
        let half = try XCTUnwrap(TokenBank(stored: 5, since: t0).spending(at: t0.addingTimeInterval(1800)))
        XCTAssertEqual(half.available(at: t0.addingTimeInterval(1800)), 4)
        XCTAssertEqual(half.nextRefill(at: t0.addingTimeInterval(1800)), t0.addingTimeInterval(3600))
    }

    func testCostsAndSpendingSeveral() throws {
        XCTAssertEqual(TokenBank.perHint, 1)
        XCTAssertEqual(TokenBank.perCheck, 1)
        XCTAssertEqual(TokenBank.cost(for: .hard), 2, "Galactic")
        XCTAssertEqual(TokenBank.cost(for: .expert), 3, "Cosmic")
        for tier in [Difficulty.beginner, .easy, .medium] { XCTAssertEqual(TokenBank.cost(for: tier), 1) }
        let t0 = Date(timeIntervalSince1970: 3_000_000)
        let two = try XCTUnwrap(TokenBank(stored: 5, since: t0).spending(3, at: t0))
        XCTAssertEqual(two.available(at: t0), 2)
        XCTAssertNil(two.spending(3, at: t0), "too few tokens spends none")
        XCTAssertNil(two.spending(0, at: t0))
    }

    func testAnAdGivesFiveButNeverPastTen() {
        let t0 = Date(timeIntervalSince1970: 4_000_000)
        XCTAssertEqual(TokenBank.perAd, 5)
        let low = TokenBank(stored: 1, since: t0).addingAdTokens(at: t0.addingTimeInterval(1800))
        XCTAssertEqual(low.available(at: t0.addingTimeInterval(1800)), 6)
        XCTAssertEqual(low.nextRefill(at: t0.addingTimeInterval(1800)), t0.addingTimeInterval(3600), "the free refill keeps its clock")
        let high = TokenBank(stored: 8, since: t0).addingAdTokens(at: t0)
        XCTAssertEqual(high.available(at: t0), 10, "capped at ten")
        XCTAssertNil(high.nextRefill(at: t0))
    }
}
