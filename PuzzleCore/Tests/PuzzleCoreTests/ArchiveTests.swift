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
        let solved: [DayKey: Set<PuzzleKind>] = [
            today: [.sudoku],
            day(12, 30): [.sudoku, .futoshiki],
            day(12, 22): [.sudoku], // outside the free window, solved while it was free
        ]
        let free = AccessPolicy(rules: rules, entitlements: .none)
        let plus = AccessPolicy(rules: rules, entitlements: .init(hasPlus: true))

        let freeSudoku = free.archiveProgress(of: .sudoku, today: today) { solved[$0] ?? [] }
        XCTAssertEqual(freeSudoku, ArchiveKindProgress(solved: 3, playable: rules.freeArchiveDays, total: 11))
        let plusFutoshiki = plus.archiveProgress(of: .futoshiki, today: today) { solved[$0] ?? [] }
        XCTAssertEqual(plusFutoshiki, ArchiveKindProgress(solved: 1, playable: 11, total: 11))
    }

    func testPerTypeDaysFollowEachDaysSet() {
        let policy = AccessPolicy(rules: rules, entitlements: .none)
        let today = day(1, 2, 2027)
        let all = policy.archiveDays(today: today)
        let expected = all.filter { DailyChallenge.kinds(on: $0).contains(.sudoku) }
        XCTAssertEqual(policy.archiveDays(of: .sudoku, today: today), expected)
        XCTAssertEqual(policy.archiveMonths(of: .sudoku, today: today).flatMap(\.days), expected)
        XCTAssertFalse(DailyChallenge.kinds(on: today).isEmpty)
    }

    func testBrowseModesRoundTripByName() {
        XCTAssertEqual(ArchiveBrowse.allCases, [.byDate, .byPuzzle])
        XCTAssertEqual(ArchiveBrowse(rawValue: "byPuzzle"), .byPuzzle)
    }
}
