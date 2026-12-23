import XCTest
@testable import PuzzleCore

final class FlightPathTests: XCTestCase {
    private let steps = (0...100).map { Double($0) / 100 }

    func testAFlightStartsAndEndsInPlace() {
        XCTAssertEqual(FlightPath.departing(at: 0).home, 1)
        XCTAssertEqual(FlightPath.departing(at: 0).opacity, 1)
        XCTAssertEqual(FlightPath.departing(at: 1).opacity, 0)
        XCTAssertEqual(FlightPath.arriving(at: 0).opacity, 0)
        XCTAssertEqual(FlightPath.arriving(at: 1).home, 1)
        XCTAssertEqual(FlightPath.arriving(at: 1).opacity, 1)
        XCTAssertEqual(FlightPath.gathering(at: 0).home, 1)
        XCTAssertEqual(FlightPath.gathering(at: 1).home, 1)
        XCTAssertEqual(FlightPath.companion(2, of: 4, at: 1).opacity, 0)
        for p in [0.0, 1] {
            XCTAssertEqual(FlightPath.cover(at: p), 0, "the screen behind shows at \(p)")
            XCTAssertEqual(FlightPath.words(at: p), 0)
        }
    }

    func testTheScreenBehindChangesUnseen() {
        XCTAssertEqual(FlightPath.cover(at: FlightPath.hidden), 1)
        XCTAssertLessThan(FlightPath.departing(at: FlightPath.hidden).home, 0.01)
    }

    func testNothingJumps() {
        for (a, b) in zip(steps, steps.dropFirst()) {
            for (was, now) in [(FlightPath.departing(at: a), FlightPath.departing(at: b)), (FlightPath.arriving(at: a), FlightPath.arriving(at: b)),
                               (FlightPath.gathering(at: a), FlightPath.gathering(at: b)),
                               (FlightPath.companion(1, of: 4, at: a), FlightPath.companion(1, of: 4, at: b))] {
                XCTAssertEqual(was.home, now.home, accuracy: 0.15, "home at \(b)")
                XCTAssertEqual(was.opacity, now.opacity, accuracy: 0.2, "opacity at \(b)")
                XCTAssertEqual(was.x, now.x, accuracy: 0.08, "x at \(b)")
                XCTAssertGreaterThan(now.scale, 0, "a body never turns inside out")
            }
            XCTAssertGreaterThanOrEqual(FlightPath.travelled(at: b), FlightPath.travelled(at: a), "stars only come closer")
        }
    }
}

final class NextLevelTests: XCTestCase {
    private func next(_ level: Difficulty, open: [Difficulty], cleared: Set<Difficulty>) -> Difficulty? {
        DailyChallenge.next(after: level, open: open, cleared: cleared.contains)
    }

    func testTheLadderLeadsUpThenEnds() {
        XCTAssertEqual(next(.beginner, open: [.beginner, .easy], cleared: [.beginner]), .easy)
        XCTAssertEqual(next(.medium, open: [.beginner, .easy, .medium, .hard], cleared: [.beginner, .easy, .medium]), .hard)
        XCTAssertNil(next(.expert, open: Difficulty.allCases, cleared: Set(Difficulty.allCases)))
        // A player who mastered lower levels can finish at the top with some left below.
        XCTAssertNil(next(.expert, open: Difficulty.allCases, cleared: [.expert]))
    }

    func testClearedLevelsAreSkipped() {
        // Solar was done first, so Lunar leads on to Stellar.
        XCTAssertEqual(next(.beginner, open: [.beginner, .easy, .medium], cleared: [.beginner, .easy]), .medium)
        // Nothing left above: back to what is still to clear.
        XCTAssertEqual(next(.easy, open: [.beginner, .easy], cleared: [.easy]), .beginner)
        XCTAssertNil(next(.beginner, open: Difficulty.allCases, cleared: Set(Difficulty.allCases)))
    }
}
