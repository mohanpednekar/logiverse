import XCTest
@testable import PuzzleCore

/// The eight queens problem and the boards built from it.
final class QueensTests: XCTestCase {
    func testCountsTheClassicSolutions() {
        // Nauck's 92 for the full board, and the known counts for smaller ones.
        let expected = [4: 2, 5: 10, 6: 4, 7: 40, 8: 92]
        for (n, count) in expected {
            XCTAssertEqual(Queens.solutions(n: n, grid: Array(repeating: 0, count: n * n)).count, count, "\(n)×\(n)")
        }
    }

    func testAttacksAlongRowsColumnsAndDiagonals() {
        let n = 8
        XCTAssertTrue(Queens.attacks(0, 7, n: n))       // same row
        XCTAssertTrue(Queens.attacks(0, 56, n: n))      // same column
        XCTAssertTrue(Queens.attacks(0, 63, n: n))      // long diagonal
        XCTAssertTrue(Queens.attacks(7, 56, n: n))      // the other diagonal
        XCTAssertFalse(Queens.attacks(0, 10, n: n))     // a knight's move away
        XCTAssertFalse(Queens.attacks(9, 9, n: n))
    }

    func testRecognisesSolutionsAndRejectsClashes() {
        // A known 8×8 answer: columns 0, 4, 7, 5, 2, 6, 1, 3.
        let cols = [0, 4, 7, 5, 2, 6, 1, 3]
        var s = Array(repeating: 0, count: 64)
        for (r, c) in cols.enumerated() { s[r * 8 + c] = 1 }
        XCTAssertTrue(Queens.isValidSolution(n: 8, s))
        var clash = s
        clash[0] = 0; clash[1] = 1 // row 0's queen moves into column 1, which row 6 holds
        XCTAssertFalse(Queens.isValidSolution(n: 8, clash))
        XCTAssertFalse(Queens.isValidSolution(n: 8, Array(repeating: 0, count: 64)))
    }

    func testGivenQueensThatClashHaveNoSolution() {
        var grid = Array(repeating: 0, count: 36)
        grid[0] = 1; grid[7] = 1 // a diagonal pair
        XCTAssertEqual(Queens.countSolutions(n: 6, grid: grid), 0)
        grid = Array(repeating: 0, count: 36)
        grid[0] = 1; grid[3] = 1 // same row
        XCTAssertEqual(Queens.countSolutions(n: 6, grid: grid), 0)
    }

    func testGeneratedBoardsAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...20 {
                let p = Queens.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, Queens.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertEqual(Queens.countSolutions(n: p.size, grid: p.givens.map { $0 ?? 0 }), 1)
                XCTAssertTrue(p.givens.allSatisfy { $0 == nil || $0 == 1 })
                if difficulty != .hard {
                    XCTAssertTrue(Queens.solvableByLogic(n: p.size, grid: p.givens.map { $0 ?? 0 }), "\(difficulty) \(seed)")
                }
            }
        }
    }

    func testLogicFindsTheLastSquareThenTheBlockingSquare() {
        // 4×4 with the queen of row 0 on column 1: the classic answer 1, 3, 0, 2.
        var grid = Array(repeating: 0, count: 16)
        grid[1] = 1
        // Row 1 has only column 3 left.
        XCTAssertEqual(Queens.nextDeduction(n: 4, grid: grid), .lastSquare(line: 1, square: 7))
        XCTAssertTrue(Queens.solvableByLogic(n: 4, grid: grid))
        // With no queens a 4×4 has two answers, so logic can't start.
        XCTAssertFalse(Queens.solvableByLogic(n: 4, grid: Array(repeating: 0, count: 16)))
    }

    func testConflictsCompletedLinesAndCrosses() throws {
        let p = PuzzleGenerator.generate(kind: .queens, difficulty: .easy, seed: 5)
        var s = GameSession(puzzle: p)
        let n = p.size
        // A cross is a note: it never conflicts and never completes anything.
        let open = try XCTUnwrap((0..<p.cellCount).first { p.givens[$0] == nil })
        XCTAssertTrue(s.cycle(open, order: [nil, 1, 0]))
        XCTAssertEqual(s.entries[open], 1)
        XCTAssertTrue(s.cycle(open, order: [nil, 1, 0]))
        XCTAssertEqual(s.entries[open], 0)
        XCTAssertTrue(s.conflicts.isEmpty)
        // Two queens side by side attack each other.
        let given = try XCTUnwrap((0..<p.cellCount).first { p.givens[$0] == 1 })
        let neighbour = given % n == 0 ? given + 1 : given - 1
        s.set(neighbour, to: 1)
        XCTAssertTrue(s.conflicts.isSuperset(of: [given, neighbour]))
        s.set(neighbour, to: nil)
        // The given queen completes its row and its column.
        XCTAssertTrue(s.completedGroups.contains(given / n))
        XCTAssertTrue(s.completedGroups.contains(n + given % n))
    }

    func testPlacingTheQueensSolvesAndCrossesDoNotMatter() {
        let p = PuzzleGenerator.generate(kind: .queens, difficulty: .medium, seed: 9)
        var s = GameSession(puzzle: p)
        // Cross out every square that stays empty, then place the queens.
        for i in 0..<p.cellCount where p.solution[i] == 0 { s.set(i, to: 0) }
        XCTAssertFalse(s.completed)
        for i in 0..<p.cellCount where p.solution[i] == 1 && p.givens[i] == nil { s.set(i, to: 1) }
        XCTAssertTrue(s.completed)
        XCTAssertEqual(s.progress, 1)
    }

    func testCheckRemovesWrongQueensAndWrongCrossesOnly() throws {
        let p = PuzzleGenerator.generate(kind: .queens, difficulty: .hard, seed: 3)
        var s = GameSession(puzzle: p)
        let wrongQueen = try XCTUnwrap((0..<p.cellCount).first { p.solution[$0] == 0 })
        let wrongCross = try XCTUnwrap((0..<p.cellCount).first { p.solution[$0] == 1 && p.givens[$0] == nil })
        let rightCross = try XCTUnwrap((0..<p.cellCount).last { p.solution[$0] == 0 && $0 != wrongQueen })
        s.set(wrongQueen, to: 1)
        s.set(wrongCross, to: 0)
        s.set(rightCross, to: 0)
        XCTAssertEqual(s.clearMistakes(), 2)
        XCTAssertNil(s.entries[wrongQueen])
        XCTAssertNil(s.entries[wrongCross])
        XCTAssertEqual(s.entries[rightCross], 0)
    }

    func testFollowingHintsPlacesEveryQueen() throws {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(1)...3 {
                let p = PuzzleGenerator.generate(kind: .queens, difficulty: difficulty, seed: seed)
                var s = GameSession(puzzle: p)
                var steps = 0
                while !s.completed {
                    let before = s.entries
                    let hint = try XCTUnwrap(s.nextHint, "\(p.id) has no hint after \(steps) steps")
                    XCTAssertEqual(s.entries, before)
                    XCTAssertNotEqual(hint.step, .mistake)
                    let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) },
                                             "\(p.id): \(hint.step) points at no open square")
                    s.set(cell, to: p.solution[cell])
                    steps += 1
                    guard steps <= p.cellCount else { return XCTFail("\(p.id) never finished") }
                }
            }
        }
    }

    func testAWrongQueenIsAMistakeHint() throws {
        let p = PuzzleGenerator.generate(kind: .queens, difficulty: .easy, seed: 2)
        var s = GameSession(puzzle: p)
        let wrong = try XCTUnwrap((0..<p.cellCount).first { p.solution[$0] == 0 })
        s.set(wrong, to: 1)
        let hint = try XCTUnwrap(s.nextHint)
        XCTAssertEqual(hint.step, .mistake)
        XCTAssertEqual(hint.focus, [wrong])
        XCTAssertTrue(hint.rule.contains("queen"))
    }
}
