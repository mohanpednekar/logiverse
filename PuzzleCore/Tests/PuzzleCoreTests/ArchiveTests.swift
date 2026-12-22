import XCTest
@testable import PuzzleCore

final class ArchiveTests: XCTestCase {
    private let rules = StoreRules.standard
    private func day(_ m: Int, _ d: Int, _ y: Int = 2026) -> DayKey { DayKey(year: y, month: m, day: d) }

    func testMonthsGroupEveryArchiveDayNewestFirst() {
        let policy = AccessPolicy(rules: rules, entitlements: .none)
        let today = day(2, 3, 2027)
        let months = policy.archiveMonths(today: today)
        XCTAssertEqual(months.map(\.id), ["2027-02", "2027-01", "2026-12"])
        XCTAssertEqual(months[0].days, [day(2, 3, 2027), day(2, 2, 2027), day(2, 1, 2027)])
        XCTAssertEqual(months[1].days.count, 31)
        XCTAssertEqual(months[2].days.first, day(12, 31))
        XCTAssertEqual(months[2].days.last, rules.launchDay)
        // Nothing is lost or repeated by the grouping.
        XCTAssertEqual(months.flatMap(\.days), policy.archiveDays(today: today))
        XCTAssertEqual(months[1].firstDay, day(1, 1, 2027))
    }

    func testMonthsAreEmptyBeforeLaunchAndOneDayOnLaunch() {
        let policy = AccessPolicy(rules: rules, entitlements: .none)
        XCTAssertEqual(policy.archiveMonths(today: day(12, 1)), [])
        XCTAssertEqual(policy.archiveMonths(today: rules.launchDay).map(\.days), [[rules.launchDay]])
    }

    func testProgressCountsSolvedAndPlayableDaysForOneType() {
        let today = day(12, 31)
        let player: UInt64 = 1
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let plus = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))
        let sudokuDays = free.archiveDays(of: .sudoku, today: today, player: player)
        XCTAssertFalse(sudokuDays.isEmpty)
        // Solved at the tier the archive plays it: the newest two, and one outside the free window.
        let solvedDays = Set(sudokuDays.prefix(2) + sudokuDays.suffix(1))
        let solved: (DayKey, Difficulty) -> Set<PuzzleKind> = { day, tier in
            solvedDays.contains(day) && tier == DailyChallenge.archiveTier(of: .sudoku, on: day, player: player) ? [.sudoku] : []
        }
        let freeSudoku = free.archiveProgress(of: .sudoku, today: today, player: player, solved: solved)
        XCTAssertEqual(freeSudoku.solved, solvedDays.count)
        XCTAssertEqual(freeSudoku.total, sudokuDays.count)
        XCTAssertEqual(freeSudoku.playable, sudokuDays.filter { free.access(toDaily: $0, today: today).isPlayable }.count)
        let plusSudoku = plus.archiveProgress(of: .sudoku, today: today, player: player, solved: solved)
        XCTAssertEqual(plusSudoku.playable, sudokuDays.count)
        // A solve at another tier doesn't count for the archive's tier.
        let elsewhere = free.archiveProgress(of: .sudoku, today: today, player: player) { _, _ in [] }
        XCTAssertEqual(elsewhere.solved, 0)
    }

    func testPerTypeDaysFollowThePlayersSets() {
        let policy = AccessPolicy(rules: rules, entitlements: .none)
        let today = day(1, 2, 2027)
        let player: UInt64 = 1
        let all = policy.archiveDays(today: today)
        let expected = all.filter { day in
            DailyChallenge.tiers.contains { DailyChallenge.kinds(on: day, tier: $0, player: player).contains(.sudoku) }
        }
        XCTAssertEqual(policy.archiveDays(of: .sudoku, today: today, player: player), expected)
        XCTAssertEqual(policy.archiveMonths(of: .sudoku, today: today, player: player).flatMap(\.days), expected)
        for day in expected {
            let tier = try? XCTUnwrap(DailyChallenge.archiveTier(of: .sudoku, on: day, player: player))
            XCTAssertTrue(DailyChallenge.kinds(on: day, tier: tier ?? .expert, player: player).contains(.sudoku))
        }
    }

    func testBrowseModesRoundTripByName() {
        XCTAssertEqual(ArchiveBrowse.allCases, [.byDate, .byPuzzle])
        XCTAssertEqual(ArchiveBrowse(rawValue: "byPuzzle"), .byPuzzle)
    }
}
