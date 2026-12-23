import XCTest
@testable import PuzzleCore

/// Most tests open every board at the same instant and finish `seconds` later.
private let opened = 1_000_000.0

private extension LeagueState {
    /// Starts a try and shows its board at `opened`.
    mutating func open(today: DayKey) -> LeagueAttempt? {
        guard let attempt = startAttempt(today: today) else { return nil }
        markOpened(attempt, at: opened)
        return attempt
    }

    @discardableResult
    mutating func recordSolve(_ attempt: LeagueAttempt, seconds: Double, aided: Bool, today: DayKey) -> Bool {
        recordSolve(attempt, at: opened + seconds, played: 0, aided: aided, today: today)
    }
}

final class LeagueTests: XCTestCase {
    private func day(_ y: Int, _ m: Int, _ d: Int) -> DayKey { DayKey(year: y, month: m, day: d) }

    // MARK: Ladder

    private func bands(_ league: League) -> [Int] {
        let b = LeagueRules.bands(in: league)
        return [b.up, b.stay, b.down]
    }

    func testBandsMoveEighthsOfTheGroup() {
        XCTAssertEqual(bands(.asteroid), [87, 13, 0])
        XCTAssertEqual(bands(.planet), [50, 13, 37])
        XCTAssertEqual(bands(.quasar), [12, 13, 75])
        XCTAssertEqual(bands(.singularity), [0, 13, 87])
        for league in League.allCases {
            let b = LeagueRules.bands(in: league)
            XCTAssertEqual(b.up + b.stay + b.down, LeagueRules.groupSize, "\(league)")
            XCTAssertGreaterThanOrEqual(b.stay, LeagueRules.groupSize / 8, "\(league)")
        }
    }

    func testRankDecidesTheNextLeague() {
        XCTAssertEqual(LeagueRules.league(after: 1, in: .asteroid), .comet)
        XCTAssertEqual(LeagueRules.league(after: 87, in: .asteroid), .comet)
        XCTAssertEqual(LeagueRules.league(after: 100, in: .asteroid), .asteroid)
        XCTAssertEqual(LeagueRules.league(after: 50, in: .planet), .magnetar)
        XCTAssertEqual(LeagueRules.league(after: 63, in: .planet), .planet)
        XCTAssertEqual(LeagueRules.league(after: 64, in: .planet), .moon)
        XCTAssertEqual(LeagueRules.league(after: 1, in: .singularity), .singularity)
        XCTAssertEqual(LeagueRules.league(after: 14, in: .singularity), .quasar)
    }

    func testTriesShrinkAsYouClimb() {
        XCTAssertEqual(League.allCases.map(\.triesPerDay), [8, 7, 6, 5, 4, 3, 2, 1])
        XCTAssertEqual(League.allCases.map(\.displayName),
                       ["Asteroid", "Comet", "Moon", "Planet", "Magnetar", "Pulsar", "Quasar", "Singularity"])
    }

    func testSingularityIsTheTopOneIn128() {
        let total = League.allCases.reduce(0) { $0 + LeagueRules.stationaryShare($1) }
        XCTAssertEqual(total, 1, accuracy: 1e-12)
        XCTAssertEqual(LeagueRules.stationaryShare(.singularity), 1.0 / 128, accuracy: 1e-12)
        XCTAssertEqual(LeagueRules.skillBand(.singularity).upperBound, 1, accuracy: 1e-12)
        XCTAssertEqual(LeagueRules.skillBand(.asteroid).lowerBound, 0)
    }

    func testTimeIsCappedPerDay() {
        XCTAssertEqual(LeagueRules.countedSeconds(nil), LeagueRules.dayCapSeconds)
        XCTAssertEqual(LeagueRules.countedSeconds(95), 95)
        XCTAssertEqual(LeagueRules.countedSeconds(99_999), LeagueRules.dayCapSeconds)
    }

    // MARK: Weeks and puzzles

    func testWeeksRunMondayToSundayWithIsoIds() {
        let week = LeagueWeek(containing: day(2026, 12, 22)) // a Tuesday
        XCTAssertEqual(week.monday, day(2026, 12, 21))
        XCTAssertEqual(week.sunday, day(2026, 12, 27))
        XCTAssertEqual(week.description, "2026-W52")
        XCTAssertEqual(LeagueWeek(containing: day(2026, 12, 27)), week)
        XCTAssertEqual(LeagueWeek(containing: day(2027, 1, 1)).description, "2026-W53")
        XCTAssertEqual(LeagueWeek(containing: day(2027, 1, 4)).description, "2027-W01")
        XCTAssertEqual(week.next.monday, day(2026, 12, 28))
    }

    func testEachTryIsANewBoardOfTheDaysKind() {
        let today = day(2026, 12, 22)
        let kind = LeagueRound.kind(on: today)
        XCTAssertTrue(LeagueRound.pool.contains(kind))
        let first = LeagueRound.puzzle(for: LeagueAttempt(day: today, number: 1))
        let second = LeagueRound.puzzle(for: LeagueAttempt(day: today, number: 2))
        XCTAssertEqual(first.kind, kind)
        XCTAssertEqual(second.kind, kind)
        XCTAssertEqual(first.difficulty, LeagueRound.difficulty)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first, LeagueRound.puzzle(for: LeagueAttempt(day: today, number: 1)))
        // League boards never collide with the day's daily of the same kind.
        XCTAssertNotEqual(first.id, DailyChallenge.puzzle(for: kind, day: today).id)
        XCTAssertGreaterThan(LeagueRound.referenceSeconds(for: first), 0)
    }

    func testLeaguePuzzlesAreFree() {
        XCTAssertFalse(StoreRules.standard.needsPlus(LeagueRound.difficulty))
    }

    func testTheWeekCoversSeveralKinds() {
        let kinds = Set((0..<28).map { LeagueRound.kind(on: day(2027, 1, 4).offset(by: $0)) })
        XCTAssertGreaterThanOrEqual(kinds.count, 5)
    }

    // MARK: Rivals

    private let flat = Array(repeating: 300.0, count: 7)

    func testRivalsAreSeededAndFasterHigherUp() {
        let week = LeagueWeek(containing: day(2026, 12, 22))
        let low = LeagueField.rivals(week: week, league: .asteroid, references: flat)
        XCTAssertEqual(low.count, LeagueRules.groupSize - 1)
        XCTAssertEqual(low, LeagueField.rivals(week: week, league: .asteroid, references: flat))
        XCTAssertNotEqual(low, LeagueField.rivals(week: week.next, league: .asteroid, references: flat))
        let high = LeagueField.rivals(week: week, league: .singularity, references: flat)
        func median(_ field: [LeagueRival]) -> Double { field.map { $0.seconds(throughDay: 7) }.sorted()[49] }
        XCTAssertLessThan(median(high), median(low))
        for rival in low + high {
            XCTAssertEqual(rival.days.count, 7)
            XCTAssertTrue(rival.days.allSatisfy { $0 > 0 && $0 <= LeagueRules.dayCapSeconds })
        }
    }

    func testThePlayerWinsTies() {
        XCTAssertEqual(LeagueField.rank(seconds: 100, among: [90, 100, 110]), 2)
        XCTAssertEqual(LeagueField.rank(seconds: 50, among: [90, 100]), 1)
    }

    // MARK: State

    func testTheNextTryIsShownBeforeItIsSpent() {
        let today = day(2026, 12, 22)
        var state = LeagueState()
        XCTAssertNil(state.nextAttempt(today: today), "must join first")
        state.join(today: today)
        XCTAssertEqual(state.nextAttempt(today: today), LeagueAttempt(day: today, number: 1))
        XCTAssertEqual(state.triesLeft(today: today), 8, "looking spends nothing")
        let first = state.startAttempt(today: today)
        XCTAssertEqual(first, LeagueAttempt(day: today, number: 1), "Start spends the try that was shown")
        XCTAssertEqual(state.nextAttempt(today: today)?.number, 2)
        for _ in 0..<7 { _ = state.startAttempt(today: today) }
        XCTAssertNil(state.nextAttempt(today: today), "none left")
    }

    func testTriesAreSpentAndOnlyTheOpenTryScores() {
        let today = day(2026, 12, 22)
        var state = LeagueState()
        XCTAssertNil(state.startAttempt(today: today), "must join first")
        state.join(today: today)
        XCTAssertEqual(state.triesLeft(today: today), 8)
        let first = try! XCTUnwrap(state.open(today: today))
        XCTAssertEqual(first.number, 1)
        XCTAssertEqual(state.openAttempt(today: today), first)
        XCTAssertFalse(state.recordSolve(first, seconds: 200, aided: true, today: today), "aided solves never count")
        XCTAssertFalse(state.recordSolve(first, seconds: 200, aided: false, today: today.offset(by: 1)), "only on its day")
        XCTAssertTrue(state.recordSolve(first, seconds: 200, aided: false, today: today))
        XCTAssertNil(state.openAttempt(today: today))
        XCTAssertFalse(state.recordSolve(first, seconds: 100, aided: false, today: today), "a try scores once")

        let second = try! XCTUnwrap(state.open(today: today))
        let third = try! XCTUnwrap(state.open(today: today)) // abandons the second
        XCTAssertFalse(state.recordSolve(second, seconds: 90, aided: false, today: today))
        XCTAssertTrue(state.recordSolve(third, seconds: 250, aided: false, today: today))
        XCTAssertEqual(state.day(today).bestSeconds, 200, "a slower try keeps the best")
        XCTAssertEqual(state.triesLeft(today: today), 5)
        for _ in 0..<5 { XCTAssertNotNil(state.open(today: today)) }
        XCTAssertNil(state.open(today: today))
    }

    func testStandingsCountTodayOnlyOnceItsDone() {
        let tuesday = day(2026, 12, 22)
        var state = LeagueState()
        state.join(today: tuesday.offset(by: -1))
        XCTAssertEqual(state.countedDays(today: tuesday), 1)
        let attempt = try! XCTUnwrap(state.open(today: tuesday))
        state.recordSolve(attempt, seconds: 120, aided: false, today: tuesday)
        XCTAssertEqual(state.countedDays(today: tuesday), 2)
        let week = LeagueWeek(containing: tuesday)
        XCTAssertEqual(state.weekSeconds(week, throughDay: 2), LeagueRules.dayCapSeconds + 120)
    }

    func testJoiningMidweekCountsOnlyFromTheJoinDay() {
        let thursday = day(2026, 12, 24)
        var state = LeagueState()
        state.join(today: thursday)
        let week = LeagueWeek(containing: thursday)
        XCTAssertEqual(state.firstDay(of: week), 3)
        XCTAssertEqual(state.firstDay(of: week.next), 0)
        let attempt = try! XCTUnwrap(state.open(today: thursday))
        state.recordSolve(attempt, seconds: 100, aided: false, today: thursday)
        XCTAssertEqual(state.weekSeconds(week, from: 3, throughDay: 4), 100)
        // Rivals are compared over the same days, Thursday to Sunday: a fast Thursday and three
        // missed days (5500 s) lose to rivals who play those four at 1000 s each (4000 s). Over
        // their whole week (7000 s) the player would have come first.
        let results = state.settle(today: thursday.offset(by: 4), rivals: rivals(at: 1000))
        XCTAssertEqual(results.first?.seconds, 100 + 3 * LeagueRules.dayCapSeconds)
        XCTAssertEqual(results.first?.rank, LeagueRules.groupSize)
        let rival = LeagueRival(name: "Test", days: [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(rival.seconds(from: 3, throughDay: 7), 22)
        XCTAssertEqual(rival.seconds(throughDay: 2), 3)
    }

    private func rivals(at seconds: Double) -> (LeagueWeek, League) -> [LeagueRival] {
        { _, _ in Array(repeating: LeagueRival(name: "Test", days: Array(repeating: seconds, count: 7)), count: 99) }
    }

    func testAFastWeekClimbsAndAMissedOneDrops() {
        let monday = day(2026, 12, 21)
        var state = LeagueState()
        state.join(today: monday)
        for offset in 0..<7 {
            let today = monday.offset(by: offset)
            let attempt = try! XCTUnwrap(state.open(today: today))
            state.recordSolve(attempt, seconds: 100, aided: false, today: today)
        }
        let results = state.settle(today: monday.offset(by: 7), rivals: rivals(at: 300))
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].rank, 1)
        XCTAssertEqual(results[0].seconds, 700)
        XCTAssertEqual(results[0].outcome, .up)
        XCTAssertEqual(state.league, .comet)
        XCTAssertEqual(state.unseenResult, results[0])
        XCTAssertEqual(state.promotionToFly, results[0], "a promotion flies the player up")
        state.markPromotionFlown(results[0])
        XCTAssertNil(state.promotionToFly, "the flight plays once")
        XCTAssertEqual(state.unseenResult, results[0], "the result itself still shows")
        let saved = try! JSONDecoder().decode(LeagueState.self, from: JSONEncoder().encode(state))
        XCTAssertNil(saved.promotionToFly, "flown stays flown across launches")
        state.markResultSeen()
        XCTAssertNil(state.unseenResult)

        // Nothing played the next week: last place, so down a league.
        let empty = state.settle(today: monday.offset(by: 14), rivals: rivals(at: 300))
        XCTAssertEqual(empty.map(\.rank), [LeagueRules.groupSize])
        XCTAssertEqual(state.league, .asteroid)
        XCTAssertEqual(state.unseenResult?.outcome, .down)
        XCTAssertNil(state.promotionToFly, "a drop has no flight")
    }

    func testStaleFlightCannotConsumeNextPromotion() {
        let monday = day(2026, 12, 21)
        var state = LeagueState()
        state.join(today: monday)
        var results: [LeagueResult] = []
        for week in 0..<2 {
            for offset in 0..<7 {
                let today = monday.offset(by: week * 7 + offset)
                let attempt = try! XCTUnwrap(state.open(today: today))
                state.recordSolve(attempt, seconds: 100, aided: false, today: today)
            }
            results += state.settle(today: monday.offset(by: (week + 1) * 7), rivals: rivals(at: 300))
        }
        XCTAssertEqual(results.count, 2)
        let first = results[0], second = results[1]
        XCTAssertEqual(state.promotionToFly, second)
        state.markPromotionFlown(first)
        XCTAssertEqual(state.promotionToFly, second)
        state.markPromotionFlown(second)
        XCTAssertNil(state.promotionToFly)
        XCTAssertEqual(state.unseenResult, second)
        state.markPromotionFlown(first)
        XCTAssertNil(state.promotionToFly)
    }

    func testALongAbsenceEndsInAsteroidQuickly() {
        let monday = day(2026, 12, 21)
        var state = LeagueState()
        state.join(today: monday)
        // Climb to Moon with two fast weeks.
        for week in 0..<2 {
            for offset in 0..<7 {
                let today = monday.offset(by: week * 7 + offset)
                if offset == 0 { state.settle(today: today, rivals: rivals(at: 300)) }
                let attempt = try! XCTUnwrap(state.open(today: today))
                state.recordSolve(attempt, seconds: 100, aided: false, today: today)
            }
        }
        state.settle(today: monday.offset(by: 14), rivals: rivals(at: 300))
        XCTAssertEqual(state.league, .moon)
        let later = monday.offset(by: 14 + 7 * 52)
        let results = state.settle(today: later, rivals: rivals(at: 300))
        XCTAssertEqual(state.league, .asteroid)
        XCTAssertLessThanOrEqual(results.count, 3)
        XCTAssertEqual(state.triesLeft(today: later), 8)
        XCTAssertLessThanOrEqual(state.results.count, LeagueRules.resultHistory)
    }

    func testAClockSetBackNeverReopensAWeek() {
        let monday = day(2026, 12, 21)
        var state = LeagueState()
        state.join(today: monday.offset(by: 7))
        XCTAssertTrue(state.settle(today: monday, rivals: rivals(at: 300)).isEmpty)
        XCTAssertEqual(state.triesLeft(today: monday), 0)
        XCTAssertNil(state.open(today: monday))
    }

    func testStateSurvivesASaveRoundTrip() throws {
        let today = day(2026, 12, 22)
        var state = LeagueState()
        state.join(today: today)
        let attempt = try XCTUnwrap(state.open(today: today))
        state.recordSolve(attempt, seconds: 321, aided: false, today: today)
        let decoded = try JSONDecoder().decode(LeagueState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded, state)
    }

    func testATryRunsOnTheRealClock() {
        let today = day(2026, 12, 22)
        var state = LeagueState()
        state.join(today: today)
        let attempt = state.startAttempt(today: today)!
        XCTAssertNil(state.elapsed(attempt, at: 5_000), "the clock waits for the board")
        state.markOpened(attempt, at: 5_000)
        state.markOpened(attempt, at: 5_050) // reopening never restarts it
        XCTAssertEqual(state.elapsed(attempt, at: 5_090.7), 90)
        // However long the player paused or left the game, the time since the board opened counts.
        XCTAssertTrue(state.recordSolve(attempt, at: 5_600, played: 420, aided: false, today: today))
        XCTAssertEqual(state.day(today).bestSeconds, 600)
        XCTAssertNil(state.day(today).openedAt)
        XCTAssertNil(state.elapsed(attempt, at: 6_000), "a solved try has no clock")
    }

    func testSettingTheClockBackNeverShortensATry() {
        let today = day(2026, 12, 22)
        var state = LeagueState()
        state.join(today: today)
        let first = state.open(today: today)!
        // The clock went back an hour mid-try: the game's own count of play still holds.
        XCTAssertTrue(state.recordSolve(first, at: opened + 100, played: 700, aided: false, today: today))
        XCTAssertEqual(state.day(today).bestSeconds, 700)
        // Set back to before the board even showed: the solve doesn't count at all.
        let second = state.open(today: today)!
        XCTAssertFalse(state.recordSolve(second, at: opened - 3_600, played: 5, aided: false, today: today))
        XCTAssertEqual(state.day(today).bestSeconds, 700)
    }

    func testSettingTheDateBackNeverReopensAMissedDay() {
        let monday = day(2026, 12, 21)
        var state = LeagueState()
        state.join(today: monday.offset(by: 2))
        XCTAssertEqual(state.triesLeft(today: monday), 0)
        XCTAssertNil(state.open(today: monday))
        XCTAssertEqual(state.triesLeft(today: monday.offset(by: 2)), 8)
        state.settle(today: monday.offset(by: 3), rivals: rivals(at: 300))
        XCTAssertEqual(state.triesLeft(today: monday.offset(by: 2)), 0, "a later day was seen")
    }

    func testThePuzzleIdNeedsNoBoard() {
        let attempt = LeagueAttempt(day: day(2026, 12, 23), number: 3)
        XCTAssertEqual(LeagueRound.puzzleID(for: attempt), LeagueRound.puzzle(for: attempt).id)
    }

    func testSavesWithMissingFieldsStillLoad() throws {
        let state = try JSONDecoder().decode(LeagueState.self, from: Data("{}".utf8))
        XCTAssertEqual(state, LeagueState())
        let record = try JSONDecoder().decode(LeagueDay.self, from: Data(#"{"triesUsed":2,"later":true}"#.utf8))
        XCTAssertEqual(record.triesUsed, 2)
        XCTAssertNil(record.openedAt)
    }

    // MARK: Games

    func testLeagueGamesHaveNoHintsAndNoCheck() {
        let attempt = LeagueAttempt(day: day(2026, 12, 22), number: 1)
        var session = GameSession(puzzle: LeagueRound.puzzle(for: attempt), leagueAttempt: attempt)
        XCTAssertNil(session.nextHint)
        session.recordHint()
        XCTAssertEqual(session.hintsUsed, 0)
        let open = (0..<session.puzzle.cellCount).first { !session.isGiven($0) }!
        let wrong = session.puzzle.kind == .nonogram ? (session.puzzle.solution[open] == 1 ? 0 : 1)
            : (session.puzzle.solution[open] == 1 ? 2 : 1)
        session.set(open, to: wrong)
        XCTAssertEqual(session.clearMistakes(), 0)
        XCTAssertEqual(session.entries[open], wrong, "Check never runs in a league game")

        // An ordinary game keeps its hints.
        var plain = GameSession(puzzle: session.puzzle)
        plain.recordHint()
        XCTAssertEqual(plain.hintsUsed, 1)
    }
}
