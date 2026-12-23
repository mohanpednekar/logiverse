import XCTest
@testable import PuzzleCore

final class UndoPenaltyTests: XCTestCase {
    private let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 11)

    private func editThenUndo(_ s: inout GameSession) {
        let cell = s.puzzle.givens.firstIndex(where: { $0 == nil })!
        XCTAssertTrue(s.set(cell, to: s.puzzle.solution[cell]))
        XCTAssertNotNil(s.undo())
    }

    func testEscalationAndInvalidActions() {
        var s = GameSession(puzzle: puzzle)
        XCTAssertNil(s.undo())
        XCTAssertEqual(s.nextUndoPenaltySeconds, 0)
        s.elapsed = 12
        for (count, total) in [(1, 0.0), (2, 1.0), (3, 3.0), (4, 6.0)] {
            editThenUndo(&s)
            XCTAssertEqual(s.undoCount, count)
            XCTAssertEqual(s.undoPenaltySeconds, total)
            XCTAssertEqual(s.nextUndoPenaltySeconds, count)
            XCTAssertEqual(s.elapsed, 12)
            XCTAssertEqual(s.effectiveElapsed, 12 + total)
            XCTAssertNil(s.undo())
            XCTAssertEqual(s.undoCount, count)
        }
    }

    func testFourLeagueBandsAndFreezeAcrossEncoding() throws {
        let multipliers = [1,1,1,1,2,2,2,3,3,4]
        let day = DayKey(year: 2027, month: 1, day: 4)
        for (league, multiplier) in zip(League.allCases, multipliers) {
            var s = GameSession(puzzle: puzzle, leagueAttempt: LeagueAttempt(day: day, number: 1, league: league))
            editThenUndo(&s)
            XCTAssertEqual(s.undoPenaltySeconds, 0)
            XCTAssertEqual(s.nextUndoPenaltySeconds, multiplier)
            s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
            editThenUndo(&s)
            editThenUndo(&s)
            XCTAssertEqual(s.undoPenaltySeconds, Double(3 * multiplier))
            XCTAssertEqual(s.nextUndoPenaltySeconds, 3 * multiplier)
        }
    }

    func testBatchUndoCountsOnceAndLegacyLeagueStaysFrozen() throws {
        let day = DayKey(year: 2026, month: 12, day: 23)
        var s = GameSession(puzzle: puzzle, leagueAttempt: LeagueAttempt(day: day, number: 1))
        s.identifyLegacyUndoLeague(.singularity)
        let cells = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
        s.beginBatch()
        for cell in cells.prefix(2) { XCTAssertTrue(s.set(cell, to: puzzle.solution[cell])) }
        s.endBatch()
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoCount, 1)
        XCTAssertEqual(s.nextUndoPenaltySeconds, 4)
        s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
        s.identifyLegacyUndoLeague(.asteroid) // stale/current state cannot replace it
        editThenUndo(&s)
        XCTAssertEqual(s.undoPenaltySeconds, 4)
        XCTAssertEqual(s.nextUndoPenaltySeconds, 8)
    }

    func testResumeAndRestart() throws {
        var s = GameSession(puzzle: puzzle)
        editThenUndo(&s)
        XCTAssertTrue(ClockStart.isRunning(s))
        s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
        editThenUndo(&s)
        XCTAssertEqual(s.undoPenaltySeconds, 1)
        XCTAssertEqual(GameSession(puzzle: puzzle).nextUndoPenaltySeconds, 0)
    }

    func testOldSaveMissingUndoFields() throws {
        var old = GameSession(puzzle: puzzle)
        old.elapsed = 42
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "manualUndoCount")
        json.removeValue(forKey: "frozenUndoMultiplier")
        let restored = try JSONDecoder().decode(GameSession.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.effectiveElapsed, 42)
        XCTAssertEqual(restored.nextUndoPenaltySeconds, 0)
    }

    func testLeagueWallClockCannotAbsorbPenalty() throws {
        let day = DayKey(year: 2027, month: 1, day: 4)
        var state = LeagueState()
        state.join(today: day)
        let attempt = try XCTUnwrap(state.startAttempt(today: day))
        state.markOpened(attempt, at: 100)
        XCTAssertTrue(state.recordSolve(attempt, at: 160, played: 10, aided: false, today: day, undoPenalty: 6))
        XCTAssertEqual(state.day(day).bestSeconds, 66)
    }
}
