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

final class CalendarMonthTests: XCTestCase {
    private let rules = StoreRules.standard
    private func day(_ m: Int, _ d: Int, _ y: Int = 2026) -> DayKey { DayKey(year: y, month: m, day: d) }

    func testArchiveDateTitlesStayGregorian() {
        let target = day(12, 23)
        let islamic = Locale(identifier: "en_US@calendar=islamic")
        let zone = TimeZone(secondsFromGMT: 0)!
        let month = target.archiveDateTitle(template: "MMMM yyyy", locale: islamic, timeZone: zone)
        XCTAssertTrue(month.contains("December"))
        XCTAssertTrue(month.contains("2026"))
        let date = target.archiveDateTitle(template: "EEEE MMMM d", locale: islamic, timeZone: zone)
        XCTAssertTrue(date.contains("Wednesday"))
        XCTAssertTrue(date.contains("December"))
        XCTAssertTrue(date.contains("23"))
    }

    func testGridStartsOnTheChosenWeekday() {
        // 1 December 2026 is a Tuesday.
        let december = CalendarMonth(year: 2026, month: 12)
        let sundayFirst = december.grid(firstWeekday: 1)
        XCTAssertEqual(sundayFirst.prefix(3).map { $0 == nil }, [true, true, false])
        XCTAssertEqual(sundayFirst[2], day(12, 1))
        let mondayFirst = december.grid(firstWeekday: 2)
        XCTAssertNil(mondayFirst[0])
        XCTAssertEqual(mondayFirst[1], day(12, 1))
        // 21 December (launch day) is a Monday: the first column of a Monday-first row.
        let launchIndex = mondayFirst.firstIndex(of: rules.launchDay)!
        XCTAssertEqual(launchIndex % 7, 0)
        for grid in [sundayFirst, mondayFirst] {
            XCTAssertEqual(grid.count % 7, 0, "every row is full")
            XCTAssertEqual(grid.compactMap { $0 }, december.days)
        }
        // 1 February 2027 is a Monday: no leading blanks when weeks start on Monday.
        XCTAssertEqual(CalendarMonth(year: 2027, month: 2).grid(firstWeekday: 2).first, day(2, 1, 2027))
    }

    func testMonthLengthsAndSteppingAcrossYears() {
        XCTAssertEqual(CalendarMonth(year: 2027, month: 2).dayCount, 28)
        XCTAssertEqual(CalendarMonth(year: 2028, month: 2).dayCount, 29)
        XCTAssertEqual(CalendarMonth(year: 2026, month: 12).dayCount, 31)
        XCTAssertEqual(CalendarMonth(year: 2026, month: 12).adding(months: 1), CalendarMonth(year: 2027, month: 1))
        XCTAssertEqual(CalendarMonth(year: 2027, month: 1).adding(months: -1), CalendarMonth(year: 2026, month: 12))
        XCTAssertEqual(CalendarMonth(year: 2027, month: 1).adding(months: -13), CalendarMonth(year: 2025, month: 12))
        XCTAssertEqual(CalendarMonth(containing: day(3, 9, 2027)).id, "2027-03")
    }

    func testCalendarMonthsRunFromLaunchToToday() {
        let policy = AccessPolicy(rules: rules, entitlements: .none)
        XCTAssertEqual(policy.calendarMonths(today: day(12, 1)), [])
        XCTAssertEqual(policy.calendarMonths(today: day(12, 31)).map(\.id), ["2026-12"])
        XCTAssertEqual(policy.calendarMonths(today: day(3, 2, 2027)).map(\.id), ["2026-12", "2027-01", "2027-02", "2027-03"])
        XCTAssertTrue(policy.isArchiveDay(rules.launchDay, today: day(12, 31)))
        XCTAssertFalse(policy.isArchiveDay(day(12, 20), today: day(12, 31)))
        XCTAssertFalse(policy.isArchiveDay(day(1, 1, 2027), today: day(12, 31)))
    }
}
