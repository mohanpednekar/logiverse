import XCTest
@testable import PuzzleCore

/// A day's daily set is drawn from its date, never stored, so it must never change once a day
/// can be played. These pins hold past sets; never edit one. To add a puzzle type to the
/// dailies, add a `DailyChallenge.poolHistory` entry that starts on a day nobody has played yet.
final class DailySetTests: XCTestCase {
    static let pinned: [String: [PuzzleKind]] = [
        "2026-12-21": [.futoshiki, .takuzu, .latinSquare, .mapColouring, .knightsTour, .towerOfHanoi,
                       .skyscrapers, .kropki, .sumCages, .loneNumbers],
        "2026-12-22": [.sudoku, .futoshiki, .nonogram, .sowing, .waterJugs, .skyscrapers, .jigsawSudoku,
                       .sumCages, .lightUp, .loneNumbers],
        "2026-12-26": [.futoshiki, .nonogram, .magicSquare, .maze, .sowing, .storehouseSowing, .waterJugs,
                       .skyscrapers, .jigsawSudoku, .sumCages],
    ]

    func testPastSetsNeverChange() {
        for (key, kinds) in Self.pinned {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            let day = DayKey(year: parts[0], month: parts[1], day: parts[2])
            XCTAssertEqual(DailyChallenge.kinds(on: day), kinds, "Daily set for \(key) changed")
        }
    }

    func testEveryDayHasTenDistinctTypesInPoolOrder() {
        let start = DayKey(year: 2026, month: 12, day: 21)
        for offset in 0..<400 {
            let day = start.offset(by: offset)
            let kinds = DailyChallenge.kinds(on: day)
            let pool = DailyChallenge.pool(on: day)
            XCTAssertEqual(kinds.count, DailyChallenge.setSize, "\(day)")
            XCTAssertEqual(Set(kinds).count, kinds.count, "\(day) repeats a type")
            XCTAssertEqual(kinds, pool.filter(kinds.contains), "\(day) is not in pool order")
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
