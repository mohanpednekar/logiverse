import XCTest
@testable import PuzzleCore

final class SlidingTilesTests: XCTestCase {
    func testAllTiersUseExactDisjointDistanceBandsAndDeterministicSeeds() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(1)...20 {
                let puzzle = PuzzleGenerator.generate(kind: .slidingTiles, difficulty: difficulty, seed: seed)
                XCTAssertEqual(puzzle, PuzzleGenerator.generate(kind: .slidingTiles, difficulty: difficulty, seed: seed))
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
                let distance = SlidingTiles.distance(puzzle.startEntries)!
                XCTAssertTrue(SlidingTiles.band(difficulty).contains(distance))
                var session = GameSession(puzzle: puzzle)
                for remaining in (1...distance).reversed() {
                    let move = MoveRules.nextMove(in: puzzle, entries: session.entries, movesMade: session.movesMade)!
                    XCTAssertTrue(session.legalMoves.contains(move))
                    XCTAssertTrue(session.make(move))
                    XCTAssertEqual(SlidingTiles.distance(session.entries), remaining - 1)
                }
                XCTAssertTrue(session.completed)
                XCTAssertEqual(LeagueScoring.reference(for: puzzle).moves, distance)
            }
        }
    }
    func testUndoHintsCheckAndSavedBoardRoundTrip() throws {
        let p = PuzzleGenerator.generate(kind: .slidingTiles, difficulty: .beginner, seed: 42)
        var s = GameSession(puzzle: p)
        let initial = s.entries
        XCTAssertFalse(s.make(PuzzleMove(from: 99, to: 0)))
        let move = MoveRules.nextMove(in: p, entries: s.entries, movesMade: 0)!
        XCTAssertEqual(Hints.next(for: s)?.focus, [move.from])
        XCTAssertTrue(s.make(move)); XCTAssertNotEqual(s.entries, initial)
        XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s)).entries, s.entries)
        XCTAssertNotNil(s.undo()); XCTAssertEqual(s.entries, initial)
        // Keep reversing a valid move until the original budget cannot finish.
        while s.canStillFinish {
            let d = SlidingTiles.distance(s.entries)!
            guard let back = s.legalMoves.first(where: { m in
                MoveRules.result(of: m, in: p, entries: s.entries).flatMap(SlidingTiles.distance).map { $0 > d } == true
            }) ?? s.legalMoves.first else { XCTFail("Missing move"); return }
            XCTAssertTrue(s.make(back))
            if s.completed { XCTFail("Unexpected solve"); return }
        }
        XCTAssertNotNil(s.check()); XCTAssertEqual(s.checksUsed, 1)
        XCTAssertGreaterThan(s.takeBackMistakes(), 0); XCTAssertTrue(s.canStillFinish)
    }
    func testRejectImpossibleAndKeepPublishedEligibilityFrozen() {
        let malformed = Puzzle(kind: .slidingTiles, difficulty: .beginner, seed: 1, size: 3,
            givens: Array(repeating: nil, count: 9), solution: SlidingTiles.goal, layout: [2,1,3,4,5,6,7,8,0])
        XCTAssertFalse(PuzzleValidator.validate(malformed).isValid)
        XCTAssertEqual(PuzzleKind.releasedKindsV1.count, 23)
        XCTAssertEqual(PuzzleKind.internalSoloKindsV1.count, 24)
        XCTAssertFalse(DailyChallenge.poolHistory.last!.pool.contains(.slidingTiles))
        XCTAssertFalse(Expedition.kinds.contains(.slidingTiles))
        XCTAssertFalse(LeagueRound.pool.contains(.slidingTiles))
        XCTAssertFalse(SharedPuzzle(kind: .slidingTiles, difficulty: .beginner, seed: 42).isPlayable)
    }
}
