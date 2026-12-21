import XCTest
@testable import PuzzleCore

/// Latin squares with extra rules: Skyscrapers and Dots.
final class SkyscrapersTests: XCTestCase {
    func testVisibleTowers() {
        XCTAssertEqual(Skyscrapers.visible([1, 2, 3, 4]), 4)
        XCTAssertEqual(Skyscrapers.visible([4, 3, 2, 1]), 1)
        XCTAssertEqual(Skyscrapers.visible([2, 4, 1, 3]), 2)
        XCTAssertEqual(Skyscrapers.visible([3, 1, 4, 2]), 2)
    }

    func testCluesFromASolutionHoldAndWrongOnesDont() {
        let s = [1, 2, 3, 4, 2, 3, 4, 1, 3, 4, 1, 2, 4, 1, 2, 3]
        let (rows, cols) = Skyscrapers.clues(n: 4, solution: s)
        XCTAssertEqual(rows[0], [4, 1])
        XCTAssertEqual(cols[0], [4, 1])
        XCTAssertTrue(Skyscrapers.isValidSolution(n: 4, s, rows: rows, cols: cols))
        var wrong = rows
        wrong[1] = [1, 1]
        XCTAssertFalse(Skyscrapers.isValidSolution(n: 4, s, rows: wrong, cols: cols))
    }

    func testGeneratedCitiesAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...8 {
                let p = Skyscrapers.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, Skyscrapers.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
            }
        }
    }

    func testAWrongViewIsAConflict() {
        let p = Skyscrapers.generate(difficulty: .easy, seed: 1)
        var s = GameSession(puzzle: p)
        // Fill the first row backwards: unless the row is a palindrome of views, a clue breaks.
        let n = p.size
        let row = (0..<n).map { p.solution[$0] }
        for c in 0..<n where p.givens[c] == nil { s.set(c, to: row[n - 1 - c]) }
        let clue = p.rowClues[0]
        let reversedHolds = (clue[0] == 0 || Skyscrapers.visible(row.reversed()) == clue[0])
            && (clue[1] == 0 || Skyscrapers.visible(row) == clue[1])
        if !reversedHolds && (0..<n).allSatisfy({ s.entries[$0] != nil }) {
            XCTAssertFalse(s.conflicts.isDisjoint(with: Set(0..<n)))
        }
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .skyscrapers, difficulty: difficulty, seed: 2)
            var s = GameSession(puzzle: p)
            var steps = 0
            while !s.completed {
                let hint = try XCTUnwrap(s.nextHint)
                XCTAssertNotEqual(hint.step, .mistake)
                let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) })
                s.set(cell, to: p.solution[cell])
                steps += 1
                guard steps <= p.cellCount else { return XCTFail("never finished") }
            }
        }
    }
}

final class KropkiTests: XCTestCase {
    func testDots() {
        XCTAssertEqual(Kropki.dot(3, 4), 1)
        XCTAssertEqual(Kropki.dot(3, 6), 2)
        XCTAssertEqual(Kropki.dot(1, 2), 1) // both: white
        XCTAssertEqual(Kropki.dot(2, 4), 2)
        XCTAssertEqual(Kropki.dot(1, 4), 0)
    }

    func testLayoutRecordsEveryDotAndTheSolutionHoldsIt() {
        let s = [1, 2, 3, 4, 2, 3, 4, 1, 3, 4, 1, 2, 4, 1, 2, 3]
        let layout = Kropki.layout(n: 4, solution: s)
        XCTAssertEqual(layout[0] % 3, 1) // 1|2: white to the right
        XCTAssertEqual(layout[0] / 3, 1) // 1 over 2: white below
        XCTAssertEqual(layout[3] % 3, 0) // the right edge has no dot
        XCTAssertTrue(Kropki.isValidSolution(n: 4, s, layout: layout))
        var other = s
        other.swapAt(0, 1)
        XCTAssertFalse(Kropki.isValidSolution(n: 4, other, layout: layout))
    }

    func testGeneratedGridsAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...8 {
                let p = Kropki.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, Kropki.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
            }
        }
    }

    func testABrokenDotIsAConflict() throws {
        let p = Kropki.generate(difficulty: .medium, seed: 3)
        var s = GameSession(puzzle: p)
        let layout = try XCTUnwrap(p.layout)
        // Find two open neighbours across a gap with no dot, and make them consecutive.
        let n = p.size
        for i in 0..<p.cellCount where i % n < n - 1 && layout[i] % 3 == 0
            && p.givens[i] == nil && p.givens[i + 1] == nil {
            s.set(i, to: 2)
            s.set(i + 1, to: 3)
            XCTAssertTrue(s.conflicts.contains(i))
            XCTAssertTrue(s.conflicts.contains(i + 1))
            return
        }
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .kropki, difficulty: difficulty, seed: 4)
            var s = GameSession(puzzle: p)
            var steps = 0
            while !s.completed {
                let hint = try XCTUnwrap(s.nextHint)
                XCTAssertNotEqual(hint.step, .mistake)
                let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) })
                s.set(cell, to: p.solution[cell])
                steps += 1
                guard steps <= p.cellCount else { return XCTFail("never finished") }
            }
        }
    }
}
