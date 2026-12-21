import PuzzleCore
import XCTest

final class ClockStartTests: XCTestCase {
    func testSoloWaitsForAMoveAndMultiplayerCountsDownTen() {
        XCTAssertEqual(ClockStart.solo, .firstMove)
        XCTAssertEqual(ClockStart.solo.countdownSeconds, 0)
        XCTAssertEqual(ClockStart.multiplayer, .countdown(seconds: 10))
        XCTAssertEqual(ClockStart.multiplayer.countdownSeconds, 10)
        XCTAssertEqual(ClockStart.countdown(seconds: -3).countdownSeconds, 0)
        XCTAssertFalse(ClockStart.solo.ticksDuringPlay, "solo play has no clock tick")
        XCTAssertTrue(ClockStart.multiplayer.ticksDuringPlay)
    }

    func testAFreshGameHasNotStartedItsClock() {
        let puzzle = PuzzleGenerator.random(kind: .latinSquare, difficulty: .easy)
        var session = GameSession(puzzle: puzzle)
        XCTAssertFalse(ClockStart.isRunning(session))

        let cell = (0..<puzzle.cellCount).first { !session.isGiven($0) }!
        session.toggleNote(1, at: cell)
        XCTAssertTrue(ClockStart.isRunning(session), "a pencil note is a move")

        var timed = GameSession(puzzle: puzzle)
        timed.elapsed = 4
        XCTAssertTrue(ClockStart.isRunning(timed), "a resumed game with time on it keeps running")
    }
}
