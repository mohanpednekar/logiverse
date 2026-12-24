import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalCalendarTests: XCTestCase {
    func testPinnedDayAndMidnightIndependentOfDeviceCalendar() throws {
        let utc = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        let west = try XCTUnwrap(CanonicalCalendar(timeZoneID: "America/Los_Angeles"))
        let day = DayKey(year: 2027, month: 1, day: 4)
        let instant = utc.boundary(of: day).addingTimeInterval(3600)
        XCTAssertEqual(utc.day(at: instant), day)
        XCTAssertEqual(west.day(at: instant), day.offset(by: -1))
        XCTAssertEqual(utc.day(at: utc.boundary(of: day.offset(by: 1))), day.offset(by: 1))
        XCTAssertNil(CanonicalCalendar(timeZoneID: "not-an-iana-zone"))
    }

    func testCompetitiveBoardCannotBuyHelp() throws {
        let day = DayKey(year: 2027, month: 1, day: 4)
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
        let session = GameSession(puzzle: puzzle, leagueAttempt: LeagueAttempt(day: day, number: 1, league: .asteroid))
        let cell = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
        XCTAssertThrowsError(try CanonicalBoardAction.set(cell: cell, value: puzzle.solution[cell]).replay(on: session))
        let moved = try CanonicalBoardAction.set(cell: cell, value: puzzle.solution[cell]).replay(on: session, admittedLeague: true)
        XCTAssertEqual(moved.entries[cell], puzzle.solution[cell])
        XCTAssertThrowsError(try CanonicalBoardAction.hint.replay(on: session, admittedLeague: true))
        XCTAssertThrowsError(try CanonicalBoardAction.deepenHint.replay(on: session, admittedLeague: true))
        XCTAssertThrowsError(try CanonicalBoardAction.check.replay(on: session, admittedLeague: true))
        XCTAssertNotEqual(session.leagueAttempt?.canonicalIdentity,
                          LeagueAttempt(day: day, number: 2, league: .asteroid).canonicalIdentity)
    }
}
