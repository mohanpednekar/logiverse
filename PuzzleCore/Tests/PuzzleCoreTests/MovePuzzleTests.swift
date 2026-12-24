import XCTest
@testable import PuzzleCore

final class PegSolitaireTests: XCTestCase {
    func testBoards() {
        XCTAssertEqual(PegSolitaire.shape(for: .easy).holes.filter { $0 }.count, 21)
        XCTAssertEqual(PegSolitaire.crossBoard(french: false).filter { $0 }.count, 33)
        XCTAssertEqual(PegSolitaire.crossBoard(french: true).filter { $0 }.count, 37)
    }

    func testGeneratedBoardsAreSolvableToTheRingedHole() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...12 {
                let p = PuzzleGenerator.generateUnchecked(kind: .pegSolitaire, difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                let start = p.startEntries
                XCTAssertEqual(start.filter { $0 == 1 }.count, PegSolitaire.shape(for: difficulty).jumps + 1)

                // Play the solver's line through a session: it ends solved.
                var s = GameSession(puzzle: p)
                XCTAssertEqual(s.entries, start)
                let plan = PegSolitaire.solve(p, entries: s.entries) ?? []
                XCTAssertEqual(plan.count, PegSolitaire.shape(for: difficulty).jumps)
                for move in plan { XCTAssertTrue(s.make(move)) }
                XCTAssertTrue(s.completed, "\(difficulty) \(seed)")
                XCTAssertEqual(s.progress, 1)
            }
        }
    }

    func testOnlyStraightJumpsOverAPegIntoAnEmptyHole() throws {
        let p = PuzzleGenerator.generate(kind: .pegSolitaire, difficulty: .medium, seed: 3)
        let s = GameSession(puzzle: p)
        let legal = s.legalMoves
        XCTAssertFalse(legal.isEmpty)
        for move in legal {
            let next = try XCTUnwrap(MoveRules.result(of: move, in: p, entries: s.entries))
            XCTAssertEqual(next[move.from], 0)
            XCTAssertEqual(next[(move.from + move.to) / 2], 0)
            XCTAssertEqual(next[move.to], 1)
        }
        // Off the board, diagonal, or onto a peg: refused.
        XCTAssertNil(MoveRules.result(of: PuzzleMove(from: 2, to: 0), in: p, entries: s.entries))
        XCTAssertNil(MoveRules.result(of: PuzzleMove(from: 16, to: 32), in: p, entries: s.entries))
    }

    func testHintsCheckAndUndoWorkInMoves() throws {
        let p = PuzzleGenerator.generate(kind: .pegSolitaire, difficulty: .medium, seed: 8)
        var s = GameSession(puzzle: p)
        // Play the first legal move each time until stuck.
        while let move = s.legalMoves.first { s.make(move) }
        if !s.completed {
            XCTAssertTrue(s.isStuck)
            XCTAssertFalse(s.canStillFinish)
            let made = s.movesMade
            let undone = s.clearMistakes()
            XCTAssertGreaterThan(undone, 0)
            XCTAssertEqual(s.movesMade, made - undone)
            XCTAssertEqual(s.undoCount, 0, "paid Check is not manual Undo")
            XCTAssertEqual(s.undoPenaltySeconds, Double(undone * (undone - 1) / 2), "the latest move is free")
            XCTAssertTrue(s.canStillFinish)
        }
        // Hints point at the next jump from wherever the board stands, without making it.
        var guard_ = 0
        while !s.completed, guard_ < 40 {
            let before = s.entries
            let hint = try XCTUnwrap(s.nextHint)
            XCTAssertEqual(hint.step, .clearPeg)
            XCTAssertEqual(s.entries, before)
            s.recordHint()
            let move = try XCTUnwrap(MoveRules.nextMove(in: p, entries: s.entries, movesMade: s.movesMade))
            XCTAssertEqual(hint.focus, [(move.from + move.to) / 2])
            XCTAssertTrue(s.make(move))
            guard_ += 1
        }
        XCTAssertTrue(s.completed)
        XCTAssertGreaterThan(s.hintsUsed, 0)
    }
}

final class SowingTests: XCTestCase {
    func testRingRunsClockwiseFromTheStore() {
        XCTAssertEqual(Sowing.ring(3), [0, 1, 2, 5, 8, 7, 6, 3])
        XCTAssertEqual(Sowing.ring(4), [0, 1, 2, 3, 7, 11, 15, 14, 13, 12, 8, 4])
    }

    func testSowingRules() {
        // Ends in an empty pit.
        XCTAssertEqual(Sowing.sow([0, 2, 0, 0, 0, 0, 0, 0], from: 1), [0, 0, 1, 1, 0, 0, 0, 0])
        // The last seed lands on a pit with seeds: lift them and keep going.
        XCTAssertEqual(Sowing.sow([0, 1, 1, 0, 0, 0, 0, 0], from: 1), [0, 0, 0, 1, 1, 0, 0, 0])
        // Into the store and round the ring.
        XCTAssertEqual(Sowing.sow([0, 0, 0, 0, 0, 0, 0, 1], from: 7), [1, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(Sowing.sow([0, 0, 0, 0, 0, 0, 3, 0], from: 6), [1, 1, 0, 0, 0, 0, 0, 1])
        // Not the store, not an empty pit.
        XCTAssertNil(Sowing.sow([1, 0, 0, 0, 0, 0, 0, 0], from: 0))
        XCTAssertNil(Sowing.sow([0, 0, 1, 0, 0, 0, 0, 0], from: 1))
    }

    func testGeneratedBoardsCanBeFinishedWithinTheLimit() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...10 {
                let p = PuzzleGenerator.generateUnchecked(kind: .sowing, difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                let limit = p.moveLimit ?? 0
                let seeds = Sowing.ring(p.size).map { p.startEntries[$0] ?? 0 }
                let fewest = Sowing.fewestSowings(seeds, budget: 64)?.count ?? 0
                XCTAssertEqual(limit, fewest + Sowing.shape(for: difficulty).slack)

                var s = GameSession(puzzle: p)
                XCTAssertEqual(s.movesLeft, limit)
                for move in Sowing.solve(p, entries: s.entries, budget: limit) ?? [] { XCTAssertTrue(s.make(move)) }
                XCTAssertTrue(s.completed, "\(difficulty) \(seed)")
                XCTAssertEqual(s.progress, 1)
            }
        }
    }

    func testRunningOutOfSowingsIsStuckAndCheckStepsBack() {
        let p = PuzzleGenerator.generate(kind: .sowing, difficulty: .hard, seed: 2)
        var s = GameSession(puzzle: p)
        // Always sow the last pit with seeds: rarely the best plan.
        while let move = s.legalMoves.last { s.make(move) }
        if !s.completed {
            XCTAssertTrue(s.isStuck)
            XCTAssertGreaterThan(s.clearMistakes(), 0)
            XCTAssertTrue(s.canStillFinish)
            while !s.completed, let move = MoveRules.nextMove(in: p, entries: s.entries, movesMade: s.movesMade) {
                let hint = s.nextHint
                XCTAssertEqual(hint?.step, .sowing)
                XCTAssertTrue(hint?.focus.contains(move.from) ?? false)
                s.make(move)
            }
            XCTAssertTrue(s.completed)
        }
    }
}

final class ShapeFitTests: XCTestCase {
    private func shape(_ cells: [(Int, Int)]) -> [GridPoint] { cells.map { GridPoint($0.0, $0.1) } }

    func testOrientations() {
        XCTAssertEqual(ShapeFit.orientations(shape([(0, 0), (0, 1), (1, 0), (1, 1)])).count, 1)
        XCTAssertEqual(ShapeFit.orientations(shape([(0, 0), (0, 1), (0, 2), (0, 3)])).count, 2)
        XCTAssertEqual(ShapeFit.orientations(shape([(0, 0), (1, 0), (2, 0), (2, 1)])).count, 8)
        XCTAssertEqual(ShapeFit.canonical(shape([(0, 0), (1, 0), (2, 0), (2, 1)])),
                       ShapeFit.canonical(shape([(0, 1), (1, 1), (2, 1), (2, 0)])), "a flip is the same piece")
    }

    func testGeneratedOutlinesFitTheirPiecesOneWayOnly() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...10 {
                let p = PuzzleGenerator.generateUnchecked(kind: .shapeFit, difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertEqual(p.shapePieces.map(\.count), ShapeFit.shape(for: difficulty).pieces)
                XCTAssertEqual(ShapeFit.countSolutions(p), 1)
                XCTAssertEqual(p.symbols, Array(1...p.shapePieces.count))
            }
        }
    }

    func testWrongShapesAndOverflowsAreConflicts() throws {
        let p = PuzzleGenerator.generate(kind: .shapeFit, difficulty: .medium, seed: 5)
        var s = GameSession(puzzle: p)
        let inside = (0..<p.cellCount).filter { p.givens[$0] == nil }
        let size = p.shapePieces[0].count
        // One more square of piece 1 than it has.
        for cell in inside.prefix(size + 1) { s.set(cell, to: 1) }
        XCTAssertEqual(s.conflicts, Set(inside.prefix(size + 1)))
        XCTAssertTrue(s.completedGroups.isEmpty)

        // Placing every piece where it belongs completes each one and solves the puzzle.
        var t = GameSession(puzzle: p)
        for cell in inside where p.solution[cell] == 1 { t.set(cell, to: 1) }
        XCTAssertEqual(t.completedGroups, [0])
        XCTAssertTrue(t.conflicts.isEmpty)
        for cell in inside where p.solution[cell] != 1 { t.set(cell, to: p.solution[cell]) }
        XCTAssertTrue(t.completed)
        XCTAssertEqual(t.completedGroups, Set(0..<p.shapePieces.count))
    }

    func testValidatorRejectsTwinPiecesAndOutlinesWithTwoAnswers() {
        // Two dominoes in a 2×2 square: same shape twice, and it fits two ways.
        let twins = Puzzle(kind: .shapeFit, difficulty: .easy, seed: 0, size: 2,
                           givens: [nil, nil, nil, nil], solution: [1, 1, 2, 2])
        XCTAssertFalse(PuzzleValidator.validate(twins).isValid)
        XCTAssertEqual(ShapeFit.countSolutions(twins), 2)
    }
}
