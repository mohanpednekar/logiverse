import XCTest
@testable import PuzzleCore

/// The Tower of Hanoi and water jugs: move puzzles with a move limit.
final class TowerOfHanoiTests: XCTestCase {
    func testOnlyTopDiscsMoveAndNeverOntoSmallerOnes() {
        // Discs 0 (smallest) and 1 on peg 0, disc 2 on peg 1.
        let state = [0, 0, 1]
        XCTAssertEqual(TowerOfHanoi.top(state, peg: 0), 0)
        XCTAssertEqual(TowerOfHanoi.move(state, from: 0, to: 2), [2, 0, 1])
        XCTAssertEqual(TowerOfHanoi.move(state, from: 0, to: 1), [1, 0, 1]) // small onto large: fine
        XCTAssertNil(TowerOfHanoi.move(state, from: 1, to: 0))               // large onto small
        XCTAssertNil(TowerOfHanoi.move(state, from: 2, to: 0))               // empty peg
        XCTAssertNil(TowerOfHanoi.move(state, from: 0, to: 0))
    }

    func testTheClassicTowerTakesTwoToTheNMinusOneMoves() {
        for n in 1...6 {
            let plan = TowerOfHanoi.fewestMoves(Array(repeating: 0, count: n), target: 2, budget: 100)
            XCTAssertEqual(plan?.count, (1 << n) - 1, "\(n) discs")
        }
    }

    func testGeneratedTowersFinishWithinTheLimit() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...10 {
                let p = TowerOfHanoi.generate(difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                var s = GameSession(puzzle: p)
                for move in TowerOfHanoi.solve(p, entries: p.startEntries, budget: TowerOfHanoi.limit(p)) ?? [] {
                    XCTAssertTrue(s.make(move))
                }
                XCTAssertTrue(s.completed, "\(difficulty) \(seed)")
            }
        }
    }

    func testHintsPointAtThePegToMoveFrom() throws {
        let p = PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .medium, seed: 5)
        let s = GameSession(puzzle: p)
        let hint = try XCTUnwrap(s.nextHint)
        XCTAssertEqual(hint.step, .nextMove)
        let next = try XCTUnwrap(MoveRules.nextMove(in: p, entries: s.entries, movesMade: 0))
        XCTAssertEqual(hint.focus, [next.from])
        XCTAssertEqual(s.entries, p.startEntries)
    }
}

final class WaterJugsTests: XCTestCase {
    func testPouringStopsWhenEmptyOrFull() {
        let caps = [8, 5, 3]
        XCTAssertEqual(WaterJugs.pour([8, 0, 0], capacities: caps, from: 0, to: 1), [3, 5, 0])
        XCTAssertEqual(WaterJugs.pour([3, 5, 0], capacities: caps, from: 1, to: 2), [3, 2, 3])
        XCTAssertEqual(WaterJugs.pour([1, 0, 3], capacities: caps, from: 0, to: 1), [0, 1, 3])
        XCTAssertNil(WaterJugs.pour([8, 0, 0], capacities: caps, from: 1, to: 0)) // nothing to pour
        XCTAssertNil(WaterJugs.pour([3, 5, 0], capacities: caps, from: 0, to: 1)) // already full
    }

    func testBachetsSplitTakesSevenPours() {
        let plan = WaterJugs.fewestPours([8, 0, 0], to: [4, 4, 0], capacities: [8, 5, 3], budget: 20)
        XCTAssertEqual(plan?.count, 7)
    }

    func testGeneratedJugsReachTheirTargetsWithinTheLimit() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...10 {
                let p = WaterJugs.generate(difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertGreaterThanOrEqual(WaterJugs.limit(p), WaterJugs.shape(for: difficulty).depth)
                var s = GameSession(puzzle: p)
                for move in WaterJugs.solve(p, entries: p.startEntries, budget: WaterJugs.limit(p)) ?? [] {
                    XCTAssertTrue(s.make(move))
                }
                XCTAssertTrue(s.completed, "\(difficulty) \(seed)")
            }
        }
    }

    func testRunningOutOfPoursIsStuckAndCheckStepsBack() {
        let p = PuzzleGenerator.generate(kind: .waterJugs, difficulty: .hard, seed: 2)
        var s = GameSession(puzzle: p)
        // Pour back and forth between the first two jugs until the limit runs out.
        var guardSteps = 0
        while !s.isStuck && !s.completed && guardSteps < 100 {
            guard let move = s.legalMoves.first else { break }
            s.make(move)
            guardSteps += 1
        }
        if !s.completed {
            XCTAssertTrue(s.isStuck)
            XCTAssertGreaterThan(s.clearMistakes(), 0)
            XCTAssertTrue(s.canStillFinish)
        }
    }
}
