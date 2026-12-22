import XCTest
@testable import PuzzleCore

/// Each player's daily sets are drawn from the date, the tier and their own seed, never stored,
/// so they must never change for that player. These pins hold one player's sets; never edit one.
/// To add a puzzle type to the dailies, add a `DailyChallenge.poolHistory` entry that starts on
/// a day nobody has played yet.
final class DailySetTests: XCTestCase {
    static let player: UInt64 = 1

    static let pinned: [String: [PuzzleKind]] = [
        "2026-12-23 beginner": [.pegSolitaire, .queens, .waterJugs, .kropki, .cageMath],
        "2026-12-23 easy": [.futoshiki, .latinSquare, .sumCages, .cageMath, .loneNumbers],
        "2026-12-23 medium": [.maze, .pegSolitaire, .sowing, .queens, .mapColouring],
        "2026-12-23 hard": [.sudoku, .takuzu, .pegSolitaire, .kropki, .jigsawSudoku],
        "2026-12-23 expert": [.maze, .shapeFit, .queens, .kropki, .loneNumbers],
        // The UI tests' day and player (`testDay`, `testPlayer` in UITestHelpers.swift).
        "2027-01-19 beginner": [.sudoku, .futoshiki, .knightsTour, .sumCages, .loneNumbers],
    ]

    func testPastSetsNeverChange() {
        for (key, kinds) in Self.pinned {
            let parts = key.split(separator: " ")
            let date = parts[0].split(separator: "-").compactMap { Int($0) }
            let day = DayKey(year: date[0], month: date[1], day: date[2])
            let tier = Difficulty(rawValue: String(parts[1]))!
            XCTAssertEqual(DailyChallenge.kinds(on: day, tier: tier, player: Self.player), kinds, "Daily set for \(key) changed")
        }
    }

    func testPlayersGetTheirOwnPicksOfTheSamePuzzles() {
        let day = DayKey(year: 2026, month: 12, day: 23)
        XCTAssertNotEqual(DailyChallenge.kinds(on: day, player: 1), DailyChallenge.kinds(on: day, player: 2))
        let shared = Set(DailyChallenge.kinds(on: day, player: 1)).intersection(DailyChallenge.kinds(on: day, player: 2))
        for kind in shared {
            // Whoever gets a type plays the same puzzle.
            XCTAssertEqual(DailyChallenge.puzzle(for: kind, day: day), DailyChallenge.puzzle(for: kind, day: day))
        }
    }

    func testEveryTierHasDistinctTypesInPoolOrder() {
        let start = DayKey(year: 2026, month: 12, day: 21)
        for offset in 0..<100 {
            let day = start.offset(by: offset)
            let pool = DailyChallenge.pool(on: day)
            for tier in DailyChallenge.tiers {
                let kinds = DailyChallenge.kinds(on: day, tier: tier, player: UInt64(offset))
                XCTAssertEqual(kinds.count, DailyChallenge.setSize, "\(day) \(tier)")
                XCTAssertEqual(Set(kinds).count, kinds.count, "\(day) \(tier) repeats a type")
                XCTAssertEqual(kinds, pool.filter(kinds.contains), "\(day) \(tier) is not in pool order")
                let extras = DailyChallenge.extras(on: day, tier: tier, player: UInt64(offset))
                XCTAssertEqual(Set(extras).union(kinds), Set(pool))
                XCTAssertTrue(Set(extras).isDisjoint(with: kinds))
            }
        }
    }

    func testSetsVaryFromDayToDay() {
        let start = DayKey(year: 2026, month: 12, day: 21)
        let sets = Set((0..<30).map { DailyChallenge.kinds(on: start.offset(by: $0), player: Self.player) })
        XCTAssertGreaterThan(sets.count, 25)
        // Over a few months every type turns up.
        let seen = Set((0..<120).flatMap { DailyChallenge.kinds(on: start.offset(by: $0), player: Self.player) })
        XCTAssertEqual(seen, Set(DailyChallenge.pool(on: start)))
    }

    func testTiersRiseInDifficulty() {
        XCTAssertEqual(DailyChallenge.tiers, Difficulty.allCases)
        let day = DayKey(year: 2026, month: 12, day: 23)
        for tier in DailyChallenge.tiers {
            let kind = DailyChallenge.kinds(on: day, tier: tier, player: Self.player)[0]
            XCTAssertEqual(DailyChallenge.puzzle(for: kind, day: day, tier: tier).difficulty, tier)
        }
    }

    func testClearingATierOpensTheNext() {
        let tiers = DailyChallenge.tiers
        XCTAssertEqual(DailyChallenge.openTiers { _ in false }, [tiers[0]])
        XCTAssertEqual(DailyChallenge.openTiers { $0 == tiers[0] }, Array(tiers.prefix(2)))
        XCTAssertEqual(DailyChallenge.openTiers { _ in true }, tiers)
        // Clearing a later tier alone opens nothing extra.
        XCTAssertEqual(DailyChallenge.openTiers { $0 == tiers[1] }, [tiers[0]])
    }

    func testMasteryLetsPlayersStartHigher() {
        let tiers = DailyChallenge.tiers
        // Mastering the first level opens the second without clearing the first today.
        XCTAssertEqual(DailyChallenge.openTiers(mastered: [tiers[0]]) { _ in false }, Array(tiers.prefix(2)))
        // Mastering the first and clearing the second today opens the third.
        XCTAssertEqual(DailyChallenge.openTiers(mastered: [tiers[0]]) { $0 == tiers[1] }, Array(tiers.prefix(3)))
        // Mastering only the second doesn't skip the first.
        XCTAssertEqual(DailyChallenge.openTiers(mastered: [tiers[1]]) { _ in false }, [tiers[0]])
    }

    func testMasteryNeedsThreeDaysInARow() {
        let d = DayKey(year: 2026, month: 12, day: 21)
        func mastered(_ days: [Int]) -> Set<Difficulty> {
            DailyChallenge.masteredTiers { $0 == .beginner ? Set(days.map { d.offset(by: $0) }) : [] }
        }
        XCTAssertEqual(DailyChallenge.masteryRun, 3)
        XCTAssertEqual(mastered([0, 1, 2]), [.beginner])
        XCTAssertEqual(mastered([0, 1, 3, 4]), [], "a missed day breaks the run")
        XCTAssertEqual(mastered([0, 1, 3, 4, 5]), [.beginner])
        XCTAssertEqual(mastered([0, 1]), [])
    }

    /// A new puzzle type joins the dailies through a new pool entry, so this fails until one
    /// is added (starting on a day nobody has played yet).
    func testNewestPoolHasEveryType() {
        let newest = DailyChallenge.poolHistory.last!.pool
        XCTAssertEqual(Set(newest), Set(PuzzleKind.allCases),
                       "Add a DailyChallenge.poolHistory entry for new puzzle types")
        XCTAssertEqual(Set(newest).count, newest.count)
        let starts = DailyChallenge.poolHistory.map(\.from)
        XCTAssertEqual(starts, starts.sorted())
    }
}

final class FinishedSessionTests: XCTestCase {
    /// Tests build finished dailies with `GameSession.finished`, so it must finish every type.
    func testFinishesEveryKindAndLevel() {
        for kind in PuzzleKind.allCases {
            for difficulty in Difficulty.allCases {
                let puzzle = PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: 3)
                XCTAssertTrue(GameSession.finished(puzzle).completed, "\(kind) \(difficulty)")
            }
        }
    }
}

final class DailyRewardsTests: XCTestCase {
    func testConstellationsAreRunsOfSevenStars() {
        let d = DayKey(year: 2027, month: 1, day: 1)
        func count(_ offsets: [Int]) -> Int { DailyRewards.constellations(stars: offsets.map { d.offset(by: $0) }) }
        XCTAssertEqual(count(Array(0..<6)), 0)
        XCTAssertEqual(count(Array(0..<7)), 1)
        XCTAssertEqual(count(Array(0..<14)), 2)
        XCTAssertEqual(count(Array(0..<6) + Array(7..<14)), 1, "a gap starts a new run")
    }

    func testCurrentRunCountsBackFromTodayOrYesterday() {
        let d = DayKey(year: 2027, month: 1, day: 10)
        let days = Set([d, d.offset(by: -1), d.offset(by: -2), d.offset(by: -4)])
        XCTAssertEqual(DailyRewards.currentRun(of: days, through: d), 3)
        XCTAssertEqual(DailyRewards.currentRun(of: days, through: d.offset(by: 1)), 3, "today may still be in progress")
        XCTAssertEqual(DailyRewards.currentRun(of: days, through: d.offset(by: 2)), 0)
    }
}

final class PublicSkyTests: XCTestCase {
    func testConstellationGroupsAreBlocksOfSevenConsecutiveStars() {
        let d = DayKey(year: 2027, month: 1, day: 1)
        let stars = (0..<16).map { d.offset(by: $0) } + [d.offset(by: 20)]
        let sky = PublicSky(stars: stars, nebulae: [d], supernovae: [])
        XCTAssertEqual(sky.constellations.count, 2)
        XCTAssertEqual(sky.constellations[0], (0..<7).map { d.offset(by: $0) })
        XCTAssertEqual(sky.constellations[1], (7..<14).map { d.offset(by: $0) })
    }

    func testStarsSitInTheSamePlaceEverywhere() throws {
        let d = DayKey(year: 2027, month: 1, day: 1)
        for offset in 0..<50 {
            let p = PublicSky.position(of: d.offset(by: offset))
            XCTAssertTrue((0..<1).contains(p.x) && (0..<1).contains(p.y))
            XCTAssertEqual(p.x, PublicSky.position(of: d.offset(by: offset)).x)
        }
        let sky = PublicSky(stars: [d.offset(by: 2), d], nebulae: [], supernovae: [d])
        XCTAssertEqual(sky.stars, [d, d.offset(by: 2)])
        XCTAssertEqual(try JSONDecoder().decode(PublicSky.self, from: JSONEncoder().encode(sky)), sky)
    }
}

final class StreakPerkTests: XCTestCase {
    func testFreeAttemptsGrowWithTheStreakAndANebulaStreakAddsTheSameAgain() {
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 6, nebulaStreak: 0), 0)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 7, nebulaStreak: 0), 1)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 30, nebulaStreak: 0), 2)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 100, nebulaStreak: 0), 3)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 365, nebulaStreak: 0), 5)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 30, nebulaStreak: 7), 3, "a Nebula streak adds on top")
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 40, nebulaStreak: 6), 2)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 400, nebulaStreak: 30), 7)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 100, nebulaStreak: 100), 6)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 365, nebulaStreak: 365), 10)
    }

    func testNothingGrowsPastAYear() {
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 1000, nebulaStreak: 1000), 10)
        XCTAssertEqual(DailyRewards.freeAttempts(starStreak: 730, nebulaStreak: 0), 5)
    }
}

final class LadderStartTests: XCTestCase {
    func testTheLadderStartsOnAnUnplayedDay() {
        // Launch was 2026-12-21; the ladder rules start after the days already played.
        XCTAssertEqual(DailyChallenge.ladderStart, DayKey(year: 2026, month: 12, day: 23))
        XCTAssertGreaterThan(DailyChallenge.ladderStart, StoreRules.bundled.launchDay)
    }
}
