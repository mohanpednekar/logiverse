import XCTest
@testable import PuzzleCore

/// A day's daily sets are drawn from its date, never stored, so they must never change once a
/// day can be played. These pins hold past sets; never edit one. To add a puzzle type to the
/// dailies, add a `DailyChallenge.poolHistory` entry that starts on a day nobody has played yet.
final class DailySetTests: XCTestCase {
    static let pinned: [String: [PuzzleKind]] = [
        "2026-12-21 easy": [.sudoku, .takuzu, .magicSquare, .queens, .towerOfHanoi],
        "2026-12-21 medium": [.sudoku, .towerOfHanoi, .waterJugs, .skyscrapers, .sumCages],
        "2026-12-21 hard": [.maze, .pegSolitaire, .queens, .mapColouring, .lightUp],
        "2026-12-22 easy": [.nonogram, .pegSolitaire, .knightsTour, .waterJugs, .sumCages],
        "2026-12-22 medium": [.futoshiki, .shapeFit, .sowing, .cageMath, .lightUp],
        "2026-12-22 hard": [.futoshiki, .magicSquare, .sowing, .queens, .knightsTour],
        "2026-12-26 easy": [.sudoku, .maze, .storehouseSowing, .kropki, .loneNumbers],
        "2026-12-26 medium": [.magicSquare, .pegSolitaire, .waterJugs, .kropki, .cageMath],
        "2026-12-26 hard": [.nonogram, .towerOfHanoi, .skyscrapers, .cageMath, .loneNumbers],
        "2026-12-21 beginner": [.nonogram, .latinSquare, .kropki, .cageMath, .lightUp],
        "2026-12-21 expert": [.sudoku, .latinSquare, .pegSolitaire, .towerOfHanoi, .lightUp],
        "2026-12-22 beginner": [.futoshiki, .takuzu, .shapeFit, .kropki, .jigsawSudoku],
        "2026-12-22 expert": [.sudoku, .waterJugs, .kropki, .sumCages, .lightUp],
        "2026-12-26 beginner": [.sudoku, .pegSolitaire, .towerOfHanoi, .sumCages, .loneNumbers],
        "2026-12-26 expert": [.latinSquare, .magicSquare, .maze, .sowing, .knightsTour],
        // The UI tests' day (`testDay` in UITestHelpers.swift): its first, Lunar tier.
        "2027-02-05 beginner": [.sudoku, .futoshiki, .takuzu, .waterJugs, .kropki],
    ]

    func testPastSetsNeverChange() {
        for (key, kinds) in Self.pinned {
            let parts = key.split(separator: " ")
            let date = parts[0].split(separator: "-").compactMap { Int($0) }
            let day = DayKey(year: date[0], month: date[1], day: date[2])
            let tier = Difficulty(rawValue: String(parts[1]))!
            XCTAssertEqual(DailyChallenge.kinds(on: day, tier: tier), kinds, "Daily set for \(key) changed")
        }
    }

    func testEveryTierHasDistinctTypesInPoolOrder() {
        let start = DayKey(year: 2026, month: 12, day: 21)
        for offset in 0..<200 {
            let day = start.offset(by: offset)
            let pool = DailyChallenge.pool(on: day)
            for tier in DailyChallenge.tiers {
                let kinds = DailyChallenge.kinds(on: day, tier: tier)
                XCTAssertEqual(kinds.count, DailyChallenge.setSize, "\(day) \(tier)")
                XCTAssertEqual(Set(kinds).count, kinds.count, "\(day) \(tier) repeats a type")
                XCTAssertEqual(kinds, pool.filter(kinds.contains), "\(day) \(tier) is not in pool order")
            }
        }
    }

    func testSetsVaryFromDayToDay() {
        let start = DayKey(year: 2026, month: 12, day: 21)
        let sets = Set((0..<30).map { DailyChallenge.kinds(on: start.offset(by: $0)) })
        XCTAssertGreaterThan(sets.count, 25)
        // Over a few months every type turns up.
        let seen = Set((0..<120).flatMap { DailyChallenge.kinds(on: start.offset(by: $0)) })
        XCTAssertEqual(seen, Set(DailyChallenge.pool(on: start)))
    }

    func testTiersRiseInDifficulty() {
        XCTAssertEqual(DailyChallenge.tiers, Difficulty.allCases)
        XCTAssertEqual(DailyChallenge.tiers, DailyChallenge.tiers.sorted())
        let day = DayKey(year: 2026, month: 12, day: 23)
        for tier in DailyChallenge.tiers {
            let kind = DailyChallenge.kinds(on: day, tier: tier)[0]
            XCTAssertEqual(DailyChallenge.puzzle(for: kind, day: day, tier: tier).difficulty, tier)
        }
    }

    func testFinishingATierOpensTheNext() {
        let day = DayKey(year: 2026, month: 12, day: 23)
        let tiers = DailyChallenge.tiers
        XCTAssertEqual(DailyChallenge.openTiers(on: day) { _ in [] }, [tiers[0]])
        // All but one of the first tier: still only the first.
        let first = DailyChallenge.kinds(on: day, tier: tiers[0])
        XCTAssertEqual(DailyChallenge.openTiers(on: day) { $0 == tiers[0] ? Set(first.dropLast()) : [] }, [tiers[0]])
        // The whole first tier opens the second.
        XCTAssertEqual(DailyChallenge.openTiers(on: day) { $0 == tiers[0] ? Set(first) : [] }, Array(tiers.prefix(2)))
        // Everything solved opens every tier; solving a later tier alone opens nothing extra.
        XCTAssertEqual(DailyChallenge.openTiers(on: day) { Set(DailyChallenge.kinds(on: day, tier: $0)) }, tiers)
        XCTAssertEqual(DailyChallenge.openTiers(on: day) { $0 == tiers[1] ? Set(DailyChallenge.pool(on: day)) : [] },
                       [tiers[0]])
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
