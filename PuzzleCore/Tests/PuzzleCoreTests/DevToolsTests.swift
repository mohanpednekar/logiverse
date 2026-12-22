import XCTest
@testable import PuzzleCore

/// Dev mode's Solve finishes any puzzle the way a player could, without setting a best time.
final class DevToolsTests: XCTestCase {
    func testSolveForDevFinishesEveryKind() {
        let day = DayKey(year: 2026, month: 12, day: 21)
        for kind in PuzzleKind.allCases {
            var session = GameSession(puzzle: DailyChallenge.puzzle(for: kind, day: day), dailyDay: day)
            XCTAssertTrue(session.solveForDev(), "\(kind) was not solved")
            XCTAssertTrue(session.completed, "\(kind) is not complete")
            XCTAssertGreaterThan(session.hintsUsed, 0, "\(kind) dev solve must count as hinted")
        }
    }

    func testSolveForDevFinishesAGameAlreadyUnderWay() {
        let day = DayKey(year: 2026, month: 12, day: 26)
        var session = GameSession(puzzle: DailyChallenge.puzzle(for: .sudoku, day: day), dailyDay: day)
        let open = (0..<session.puzzle.cellCount).first { !session.isGiven($0) }!
        // A wrong entry is overwritten with the right one.
        session.set(open, to: session.puzzle.solution[open] % 9 + 1)
        XCTAssertTrue(session.solveForDev())
        XCTAssertEqual(session.entries[open], session.puzzle.solution[open])
    }
}
