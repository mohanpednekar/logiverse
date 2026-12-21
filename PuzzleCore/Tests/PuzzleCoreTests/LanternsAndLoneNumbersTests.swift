import XCTest
@testable import PuzzleCore

final class LightUpTests: XCTestCase {
    func testSightStopsAtWalls() {
        // 3×3 with a wall in the middle: the top-left cell sees its row and column only.
        var layout = [Int](repeating: LightUp.white, count: 9)
        layout[4] = LightUp.plainWall
        let b = LightUp.Board(n: 3, layout: layout)
        XCTAssertEqual(Set(b.sight(0)), [0, 1, 2, 3, 6])
        XCTAssertEqual(Set(b.sight(1)), [0, 1, 2]) // the wall below cuts the column
    }

    func testAZeroWallKeepsItsNeighboursDark() {
        var layout = [Int](repeating: LightUp.white, count: 9)
        layout[4] = 0
        let b = LightUp.Board(n: 3, layout: layout)
        var st = LightUp.startState(b)
        XCTAssertTrue(LightUp.propagate(b, &st))
        for i in [1, 3, 5, 7] { XCTAssertEqual(st[i], 0) }
        // Two opposite corners light everything, either pair, so the grid has two answers.
        XCTAssertEqual(LightUp.countSolutions(b), 2)
    }

    func testGeneratedLevelsAreValidAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...5 {
                let p = LightUp.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, LightUp.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
            }
        }
    }

    func testTwoBulbsInSightAreAConflict() throws {
        let p = LightUp.generate(difficulty: .easy, seed: 2)
        let b = LightUp.board(p)
        let pair = try XCTUnwrap(p.solution.indices.first { b.isWhite($0) && b.sight($0).count > 1 })
        let other = try XCTUnwrap(b.sight(pair).first { $0 != pair })
        var entries = p.givens
        entries[pair] = 1
        entries[other] = 1
        XCTAssertTrue(Rules.conflicts(in: p, entries: entries).isSuperset(of: [pair, other]))
        XCTAssertTrue(Rules.litCells(in: p, entries: entries).isSuperset(of: Set(b.sight(pair))))
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .lightUp, difficulty: difficulty, seed: 4)
            try followMarkHints(p)
        }
    }
}

final class LoneNumbersTests: XCTestCase {
    func testRulesOnASmallGrid() {
        let numbers = [1, 2, 1,
                       2, 3, 1,
                       3, 1, 2]
        // Shading the top-right 1 clears row 1 and column 3, and the rest stays joined.
        XCTAssertTrue(LoneNumbers.isValidSolution(n: 3, [0, 0, 1, 0, 0, 0, 0, 0, 0], numbers: numbers))
        XCTAssertFalse(LoneNumbers.isValidSolution(n: 3, [0, 0, 0, 0, 0, 0, 0, 0, 0], numbers: numbers))
        // Two shaded cells side by side break the rules.
        XCTAssertFalse(LoneNumbers.isValidSolution(n: 3, [1, 1, 0, 0, 0, 0, 0, 0, 0], numbers: numbers))
    }

    func testAnyLegalShadingCounts() {
        // A Latin square needs no shading, but shading a corner also breaks no rule, so the grid
        // has more than one answer under the real rules.
        let numbers = [1, 2, 3, 2, 3, 1, 3, 1, 2]
        XCTAssertTrue(LoneNumbers.isValidSolution(n: 3, [1, 0, 0, 0, 0, 0, 0, 0, 0], numbers: numbers))
        XCTAssertEqual(LoneNumbers.countSolutions(n: 3, numbers: numbers), 2)
        XCTAssertFalse(LoneNumbers.solvableByLogic(n: 3, numbers: numbers))
    }

    func testNoExtraCellCanBeShaded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...8 {
                let p = LoneNumbers.generate(difficulty: difficulty, seed: seed)
                let numbers = p.layout ?? []
                for i in p.solution.indices where p.solution[i] == 0 {
                    var more = p.solution
                    more[i] = 1
                    XCTAssertFalse(LoneNumbers.isValidSolution(n: p.size, more, numbers: numbers),
                                   "\(difficulty) \(seed): shading cell \(i) as well is legal")
                }
            }
        }
    }

    func testSandwichKeepsTheMiddle() {
        let numbers = [2, 1, 2, 3,
                       1, 2, 3, 4,
                       3, 4, 1, 2,
                       4, 3, 4, 1]
        let step = LoneNumbers.next(n: 4, numbers: numbers, [Int](repeating: -1, count: 16))
        guard case .deduce(let d) = step else { return XCTFail("expected a deduction") }
        XCTAssertFalse(d.shaded)
    }

    func testGeneratedLevelsAreValidAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...5 {
                let p = LoneNumbers.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, LoneNumbers.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
            }
        }
    }

    func testTouchingShadesAndRepeatedKeepsAreConflicts() throws {
        let p = LoneNumbers.generate(difficulty: .medium, seed: 1)
        var entries = [Int?](repeating: nil, count: p.cellCount)
        entries[0] = 1
        entries[1] = 1
        XCTAssertTrue(Rules.conflicts(in: p, entries: entries).isSuperset(of: [0, 1]))
        let g = p.layout ?? []
        let n = p.size
        if let twin = (1..<n).first(where: { g[$0] == g[0] }) {
            var kept = [Int?](repeating: nil, count: p.cellCount)
            kept[0] = 0
            kept[twin] = 0
            XCTAssertEqual(Rules.conflicts(in: p, entries: kept), [0, twin])
        }
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .loneNumbers, difficulty: difficulty, seed: 4)
            try followMarkHints(p)
        }
    }

    func testNikoliIsCreditedButNotABrand() {
        for kind in [PuzzleKind.lightUp, .loneNumbers] {
            XCTAssertFalse(kind.isBranded)
            XCTAssertEqual(kind.credit?.contains("Nikoli"), true)
        }
    }
}

/// Follows hints on a puzzle played by marking cells 1 or 0, filling each focused cell with its
/// answer, until the puzzle is solved.
private func followMarkHints(_ p: Puzzle, file: StaticString = #filePath, line: UInt = #line) throws {
    var s = GameSession(puzzle: p)
    var steps = 0
    while !s.completed {
        let hint = try XCTUnwrap(s.nextHint, file: file, line: line)
        XCTAssertNotEqual(hint.step, .mistake, file: file, line: line)
        let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) }, file: file, line: line)
        s.set(cell, to: p.solution[cell])
        steps += 1
        guard steps <= p.cellCount else { return XCTFail("never finished", file: file, line: line) }
    }
}
