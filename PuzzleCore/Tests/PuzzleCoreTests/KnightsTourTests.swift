import XCTest
@testable import PuzzleCore

/// The knight's tour as a numbering puzzle.
final class KnightsTourTests: XCTestCase {
    func testMovesAndDistances() {
        let m = KnightsTour.moves(5)
        XCTAssertEqual(Set(m[0]), [7, 11])        // a corner has two moves
        XCTAssertEqual(m[12].count, 8)            // the centre has eight
        XCTAssertTrue(KnightsTour.isKnightMove(0, 7, n: 5))
        XCTAssertFalse(KnightsTour.isKnightMove(0, 6, n: 5))
        let d = KnightsTour.distances(5, moves: m)
        XCTAssertEqual(d[0][7], 1)
        XCTAssertEqual(d[0][24], 4)
        XCTAssertTrue(KnightsTour.reachable(0, 24, in: 6, distances: d))
        XCTAssertFalse(KnightsTour.reachable(0, 24, in: 5, distances: d)) // wrong colour
    }

    func testRandomToursVisitEverySquareByKnightMoves() {
        for n in [5, 6] {
            for seed in UInt64(0)...5 {
                var rng = SeededRandom(seed: seed)
                let tour = KnightsTour.randomTour(n: n, rng: &rng)
                XCTAssertEqual(Set(tour).count, n * n)
                for k in 1..<tour.count { XCTAssertTrue(KnightsTour.isKnightMove(tour[k - 1], tour[k], n: n)) }
            }
        }
    }

    func testValidSolutionsAndCounts() {
        var rng = SeededRandom(seed: 3)
        let tour = KnightsTour.randomTour(n: 5, rng: &rng)
        var s = [Int](repeating: 0, count: 25)
        for (k, square) in tour.enumerated() { s[square] = k + 1 }
        XCTAssertTrue(KnightsTour.isValidSolution(n: 5, s))
        XCTAssertEqual(KnightsTour.countSolutions(n: 5, grid: s), 1)
        var swapped = s
        swapped.swapAt(tour[3], tour[10])
        XCTAssertFalse(KnightsTour.isValidSolution(n: 5, swapped))
        // A repeated given has no answer.
        var twice = [Int](repeating: 0, count: 25)
        twice[0] = 1; twice[24] = 1
        XCTAssertEqual(KnightsTour.countSolutions(n: 5, grid: twice), 0)
    }

    func testGeneratedToursAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...10 {
                let p = KnightsTour.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, KnightsTour.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                if difficulty == .hard {
                    XCTAssertEqual(p.givens.compactMap { $0 }.count, KnightsTour.fewestGivens, "\(seed)")
                } else if difficulty == .expert {
                    let count = p.givens.compactMap { $0 }.count
                    XCTAssertGreaterThanOrEqual(count, KnightsTour.fewestExpertGivens, "\(seed)")
                    XCTAssertLessThanOrEqual(count, KnightsTour.fewestGivens, "\(seed)")
                } else {
                    XCTAssertTrue(KnightsTour.solvableByLogic(n: p.size, grid: p.givens.map { $0 ?? 0 }))
                }
            }
        }
    }

    func testConflictsAreRepeatsAndBrokenSteps() {
        var entries: [Int?] = Array(repeating: nil, count: 25)
        entries[0] = 1; entries[7] = 2   // a knight's move: fine
        XCTAssertTrue(KnightsTour.conflicts(n: 5, entries).isEmpty)
        entries[8] = 3                    // next to 2: not a knight's move
        XCTAssertEqual(KnightsTour.conflicts(n: 5, entries), [7, 8])
        entries[8] = nil
        entries[24] = 1                   // 1 twice
        XCTAssertEqual(KnightsTour.conflicts(n: 5, entries), [0, 24, 7]) // and 24 is no knight's move from 2
    }

    func testFillingTheTourSolves() {
        let p = PuzzleGenerator.generate(kind: .knightsTour, difficulty: .easy, seed: 6)
        var s = GameSession(puzzle: p)
        for i in 0..<p.cellCount where p.givens[i] == nil { s.set(i, to: p.solution[i]) }
        XCTAssertTrue(s.completed)
        XCTAssertTrue(Rules.groups(of: p).isEmpty)
    }

    func testHintsPointAtSquaresUntilTheTourIsDone() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .knightsTour, difficulty: difficulty, seed: 2)
            var s = GameSession(puzzle: p)
            var steps = 0
            while !s.completed {
                let before = s.entries
                let hint = try XCTUnwrap(s.nextHint, "\(p.id) after \(steps) steps")
                XCTAssertEqual(s.entries, before)
                XCTAssertNotEqual(hint.step, .mistake)
                let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) })
                s.set(cell, to: p.solution[cell])
                steps += 1
                guard steps <= p.cellCount else { return XCTFail("\(p.id) never finished") }
            }
        }
    }
}
