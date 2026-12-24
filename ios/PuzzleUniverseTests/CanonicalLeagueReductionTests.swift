import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class CanonicalLeagueReductionTests: XCTestCase {
    @MainActor
    func testFreeAdmissionContinuousCompetitiveTimeAndNoSyntheticWeeklySettlement() throws {
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let day = DayKey(year: 2027, month: 1, day: 4)
        let date = calendar.boundary(of: day).addingTimeInterval(3600)
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = "Etc/UTC"
        initial.tokens = TokenBank(stored: 10, since: date)
        let bytes = try JSONEncoder().encode(initial)
        let refreshed = try ProgressStore.reduceCanonicalRefresh(snapshot: bytes, trustedDate: date)
        let prepared = try JSONDecoder().decode(SaveData.self, from: refreshed.snapshot)
        let attempt = try XCTUnwrap(prepared.league?.nextAttempt(today: day))
        XCTAssertEqual(prepared.league?.hasJoined, false)
        let id = UUID()
        var result = try ProgressStore.reduceCanonicalSolo(snapshot: refreshed.snapshot,
            command: .start(.league(attempt), seed: 0), operationID: id, trustedDate: date)
        XCTAssertEqual(result.photonCost, 0)
        XCTAssertTrue(result.eventIDs.contains("league-try:\(attempt.canonicalIdentity)"))
        let puzzle = result.session.puzzle
        let started = try JSONDecoder().decode(SaveData.self, from: result.snapshot)
        XCTAssertEqual(started.league?.day(day).triesUsed, 1)
        XCTAssertEqual(started.tokens?.stored, 10)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
            command: .start(.league(attempt), seed: 0), operationID: UUID(), trustedDate: date))
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
            command: .restart(id: puzzle.id, expectedAttempt: id), operationID: UUID(), trustedDate: date))
        // The board was disconnected for an hour. Server time, not active local time,
        // remains the lower bound for the score.
        let returned = date.addingTimeInterval(3600)
        for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
            result = try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
                command: .board(id: puzzle.id, expectedAttempt: id, action: .set(cell: cell, value: puzzle.solution[cell])),
                operationID: UUID(), trustedDate: returned, activeElapsed: 0)
            if result.session.completed { break }
        }
        XCTAssertTrue(result.session.completed)
        let solved = try JSONDecoder().decode(SaveData.self, from: result.snapshot)
        XCTAssertTrue(solved.league?.hasJoined == true)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(solved.league?.day(day).bestSeconds), 3600)
        XCTAssertEqual(solved.canonicalLeagueScores?.count, 1)
        let nextWeek = calendar.boundary(of: day.offset(by: 7))
        let settled = try ProgressStore.reduceCanonicalRefresh(snapshot: result.snapshot, trustedDate: nextWeek)
        XCTAssertTrue(settled.events.filter({ $0.hasPrefix("league-settlement:") }).isEmpty)
        let after = try JSONDecoder().decode(SaveData.self, from: settled.snapshot)
        XCTAssertEqual(after.league, solved.league)
        XCTAssertEqual(after.tokens?.leagueBonus, 0)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(after.tokens?.stored), try XCTUnwrap(solved.tokens?.stored))
        XCTAssertEqual(after.tokens?.earned, solved.tokens?.earned)
        XCTAssertEqual(after.tokens?.purchased, solved.tokens?.purchased)
        XCTAssertEqual(after.canonicalLeagueScores, solved.canonicalLeagueScores)
        XCTAssertTrue(after.league?.needsVerifiedRank(today: day.offset(by: 7)) == true)
        let repeated = try ProgressStore.reduceCanonicalRefresh(snapshot: settled.snapshot, trustedDate: nextWeek)
        let again = try JSONDecoder().decode(SaveData.self, from: repeated.snapshot)
        XCTAssertTrue(repeated.events.filter({ $0.hasPrefix("league-settlement:") }).isEmpty)
        XCTAssertEqual(after.tokens, again.tokens)
        XCTAssertEqual(after.league, again.league)
        // Long return beyond Game Center retention: solo still spends only its
        // available balance, while the exact held League stays closed and unpaid.
        let later = nextWeek.addingTimeInterval(40 * 86400)
        let solo = try ProgressStore.reduceCanonicalSolo(snapshot: repeated.snapshot,
            command: .start(.new(.sudoku, .beginner), seed: 9), operationID: UUID(), trustedDate: later)
        let independent = try JSONDecoder().decode(SaveData.self, from: solo.snapshot)
        XCTAssertEqual(solo.photonCost, 1)
        XCTAssertEqual(independent.league, after.league)
        XCTAssertEqual(independent.tokens?.leagueBonus, 0)
        XCTAssertEqual(independent.tokens?.earned, after.tokens?.earned)
        XCTAssertNil(independent.league?.nextAttempt(today: calendar.day(at: later)))
        XCTAssertTrue(solo.eventIDs.filter { $0.hasPrefix("league-settlement:") }.isEmpty)
        let projected = ProgressStore.canonicalProjection()
        let scope = CanonicalScope(cloudUser: "test", gamePlayer: "test", environment: .internalTest)
        try projected.showCanonical(.init(state: CanonicalState(scope: scope, snapshot: solo.snapshot), versionToken: "1"))
        XCTAssertTrue(projected.walletReady)
        XCTAssertTrue(projected.leagueRankPending)
    }

    @MainActor
    func testLateJoinScoreIncludesEveryMissedDayAndAcknowledgedBasis() throws {
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let day = DayKey(year: 2027, month: 1, day: 10) // Sunday
        let date = calendar.boundary(of: day).addingTimeInterval(3600)
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = "Etc/UTC"
        let refreshed = try ProgressStore.reduceCanonicalRefresh(snapshot: JSONEncoder().encode(initial), trustedDate: date)
        let prepared = try JSONDecoder().decode(SaveData.self, from: refreshed.snapshot)
        let attempt = try XCTUnwrap(prepared.league?.nextAttempt(today: day))
        let id = UUID()
        var result = try ProgressStore.reduceCanonicalSolo(snapshot: refreshed.snapshot, command: .start(.league(attempt), seed: 0),
            operationID: id, trustedDate: date)
        let puzzle = result.session.puzzle
        for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
            result = try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
                command: .board(id: puzzle.id, expectedAttempt: id, action: .set(cell: cell, value: puzzle.solution[cell])),
                operationID: UUID(), trustedDate: date.addingTimeInterval(30))
            if result.session.completed { break }
        }
        XCTAssertTrue(result.session.completed)
        let solved = try JSONDecoder().decode(SaveData.self, from: result.snapshot)
        let week = LeagueWeek(containing: day)
        let statement = try XCTUnwrap(solved.canonicalLeagueScores?[week.monday.description])
        XCTAssertEqual(statement.basis, CanonicalLeagueScore.fullWeekBasis)
        XCTAssertEqual(statement.seconds, Int(6 * LeagueRules.dayCapSeconds) + 30)
        XCTAssertTrue(result.eventIDs.contains("league-score:\(statement.identity)"))
    }

    @MainActor
    func testExpiredLeagueBoardNotReopenedByOldDeviceClock() throws {
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let day = DayKey(year: 2027, month: 1, day: 4)
        let date = calendar.boundary(of: day)
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = "Etc/UTC"
        let prepared = try ProgressStore.reduceCanonicalRefresh(snapshot: JSONEncoder().encode(initial), trustedDate: date)
        let state = try JSONDecoder().decode(SaveData.self, from: prepared.snapshot)
        let attempt = try XCTUnwrap(state.league?.nextAttempt(today: day))
        let id = UUID()
        let started = try ProgressStore.reduceCanonicalSolo(snapshot: prepared.snapshot,
            command: .start(.league(attempt), seed: 0), operationID: id, trustedDate: date)
        let midnight = calendar.boundary(of: day.offset(by: 1))
        let refreshed = try ProgressStore.reduceCanonicalRefresh(snapshot: started.snapshot, trustedDate: midnight)
        let snapshot = try JSONDecoder().decode(SaveData.self, from: refreshed.snapshot)
        XCTAssertNil(snapshot.inProgress[started.session.puzzle.id])
        XCTAssertNil(snapshot.canonicalAttemptIDs?[started.session.puzzle.id])
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: refreshed.snapshot,
            command: .start(.league(attempt), seed: 0), operationID: UUID(), trustedDate: date))
    }

    @MainActor
    func testDailyAdmissionUsesPinnedCalendarAndRealDailyIdentity() throws {
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let day = DayKey(year: 2027, month: 1, day: 4)
        let date = calendar.boundary(of: day)
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = "Etc/UTC"
        let kind = try XCTUnwrap(DailyChallenge.kinds(on: day, tier: .beginner, player: 42).first)
        let id = UUID()
        let result = try ProgressStore.reduceCanonicalSolo(snapshot: JSONEncoder().encode(initial),
            command: .start(.daily(kind, day, tier: .beginner), seed: 99), operationID: id, trustedDate: date)
        XCTAssertEqual(result.session.dailyDay, day)
        XCTAssertEqual(result.session.puzzle, DailyChallenge.puzzle(for: kind, day: day, tier: .beginner))
        XCTAssertEqual(result.photonCost, 1)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: result.snapshot,
            command: .start(.daily(kind, day.offset(by: 1), tier: .beginner), seed: 99), operationID: UUID(), trustedDate: date))
    }
    @MainActor
    func testGlobalLeagueMidnightIsIndependentOfPinnedDailyTimezone() throws {
        let local = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Asia/Kolkata"))
        let monday = DayKey(year: 2027, month: 1, day: 4)
        let now = local.boundary(of: monday).addingTimeInterval(60)
        let utc = CanonicalCalendar.globalLeague
        let sunday = monday.offset(by: -1)
        XCTAssertEqual(local.day(at: now), monday)
        XCTAssertEqual(utc.day(at: now), sunday)
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = local.timeZoneID
        let refreshed = try ProgressStore.reduceCanonicalRefresh(snapshot: JSONEncoder().encode(initial), trustedDate: now)
        let state = try JSONDecoder().decode(SaveData.self, from: refreshed.snapshot)
        XCTAssertEqual(state.canonicalLeagueCalendarVersion, CanonicalCalendar.leagueCalendarVersion)
        XCTAssertEqual(state.league?.week, LeagueWeek(containing: sunday))
        let attempt = try XCTUnwrap(state.league?.nextAttempt(today: sunday))
        let started = try ProgressStore.reduceCanonicalSolo(snapshot: refreshed.snapshot,
            command: .start(.league(attempt), seed: 0), operationID: UUID(), trustedDate: now)
        XCTAssertEqual(started.session.leagueAttempt?.day, sunday)
        let dailyKind = try XCTUnwrap(DailyChallenge.kinds(on: monday, tier: .beginner, player: 42).first)
        let daily = try ProgressStore.reduceCanonicalSolo(snapshot: refreshed.snapshot,
            command: .start(.daily(dailyKind, monday, tier: .beginner), seed: 0), operationID: UUID(), trustedDate: now)
        XCTAssertEqual(daily.session.dailyDay, monday)
        let boundary = utc.boundary(of: monday)
        let advanced = try ProgressStore.reduceCanonicalRefresh(snapshot: started.snapshot, trustedDate: boundary)
        let after = try JSONDecoder().decode(SaveData.self, from: advanced.snapshot)
        XCTAssertNil(after.inProgress[started.session.puzzle.id])
        XCTAssertEqual(after.league?.week, LeagueWeek(containing: monday))
    }

    @MainActor
    func testRefusesToReinterpretRetainedLocalLeagueWeekWithoutCalendarProvenance() throws {
        var initial = SaveData()
        initial.playerSeed = 42
        initial.canonicalTimeZoneID = "Asia/Kolkata"
        var league = LeagueState()
        let day = DayKey(year: 2027, month: 1, day: 4)
        league.join(today: day)
        initial.league = league
        let now = CanonicalCalendar.globalLeague.boundary(of: day)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalRefresh(snapshot: JSONEncoder().encode(initial), trustedDate: now))
    }

}
