import XCTest
@testable import PuzzleCore

/// Sudoku variants drawn with regions and cages: Jigsaw Sudoku and Sum Cages.
final class RegionsTests: XCTestCase {
    func testJigsawRegionsAreConnectedAndEvenlySized() {
        for n in 5...8 {
            for seed in UInt64(0)..<6 {
                var rng = SeededRandom(seed: seed)
                let layout = Regions.jigsaw(n: n, rng: &rng, trades: n * n * 3)
                XCTAssertTrue(Regions.isJigsaw(n: n, layout: layout), "n \(n) seed \(seed)")
                XCTAssertEqual(Regions.groups(layout).count, n)
            }
        }
    }

    func testCagesCoverTheGridWithoutRepeats() {
        let p = SumCages.generate(difficulty: .easy, seed: 3)
        let cages = p.cages ?? []
        XCTAssertTrue(SumCages.coversGrid(n: p.size, cages: cages))
        for cage in cages {
            let values = cage.cells.map { p.solution[$0] }
            XCTAssertEqual(Set(values).count, values.count)
            XCTAssertEqual(values.reduce(0, +), cage.target)
        }
    }
}

final class JigsawSudokuTests: XCTestCase {
    func testGeneratedLevelsAreValidAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...5 {
                let p = JigsawSudoku.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, JigsawSudoku.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
            }
        }
    }

    func testARepeatInARegionIsAConflict() throws {
        let p = JigsawSudoku.generate(difficulty: .easy, seed: 1)
        let region = try XCTUnwrap(Regions.groups(p.layout ?? []).first)
        // Two cells of the region that sit in different rows and columns, so only the region rule breaks.
        var pairs: [(Int, Int)] = []
        for a in region {
            for b in region where a != b && a / p.size != b / p.size && a % p.size != b % p.size {
                pairs.append((a, b))
            }
        }
        let pair = try XCTUnwrap(pairs.first)
        var entries = [Int?](repeating: nil, count: p.cellCount)
        entries[pair.0] = 1
        entries[pair.1] = 1
        XCTAssertEqual(Rules.conflicts(in: p, entries: entries), [pair.0, pair.1])
    }

    func testRegionsAreRuleGroups() {
        let p = JigsawSudoku.generate(difficulty: .medium, seed: 2)
        XCTAssertEqual(Rules.groups(of: p).count, 3 * p.size)
        XCTAssertEqual(Rules.completedGroups(in: p, entries: p.solution.map { $0 }).count, 3 * p.size)
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .jigsawSudoku, difficulty: difficulty, seed: 4)
            try followHints(p)
        }
    }

    func testTheJapaneseNameAvoidsTheWordSudoku() {
        XCTAssertEqual(PuzzleKind.jigsawSudoku.displayName(regionCode: "JP"), "Jigsaw Number Place")
        XCTAssertEqual(PuzzleKind.jigsawSudoku.displayName(regionCode: "GB"), "Jigsaw Sudoku")
    }
}

final class SumCagesTests: XCTestCase {
    func testCageRuleNarrowsATwoCellCage() {
        // A 6×6 cage of two cells totalling 11 can only be 5 and 6.
        let cage = Cage(cells: [0, 1], target: 11, operation: .add)
        var masks = LatinCSP.masks(n: 6, grid: [Int](repeating: 0, count: 36))
        XCTAssertTrue(SumCages.rule(n: 6, cages: [cage])(&masks))
        XCTAssertEqual(LatinCSP.values(masks[0], n: 6), [5, 6])
        XCTAssertEqual(LatinCSP.values(masks[1], n: 6), [5, 6])
    }

    func testGeneratedLevelsAreValidAndSolvedByLogic() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...(difficulty == .hard ? 2 : 5) {
                let p = SumCages.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, SumCages.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
                XCTAssertTrue(SumCages.solvableByLogic(n: p.size, grid: p.givens.map { $0 ?? 0 }, cages: p.cages ?? []))
            }
        }
    }

    func testAFullCageWithTheWrongTotalIsAConflict() throws {
        let p = SumCages.generate(difficulty: .easy, seed: 5)
        let cage = try XCTUnwrap(p.cages?.first)
        var entries = [Int?](repeating: nil, count: p.cellCount)
        for c in cage.cells { entries[c] = p.solution[c] }
        XCTAssertTrue(Rules.conflicts(in: p, entries: entries).isEmpty)
        // Swap in a different number for one cell; if it doesn't repeat, the total is now wrong.
        let cell = cage.cells[0]
        let other = (1...p.size).first { v in v != p.solution[cell] && !cage.cells.contains { entries[$0] == v } }
        entries[cell] = try XCTUnwrap(other)
        XCTAssertTrue(Rules.conflicts(in: p, entries: entries).contains(cell))
    }

    func testBoxesAndCagesAreRuleGroups() {
        let p = SumCages.generate(difficulty: .easy, seed: 6)
        XCTAssertEqual(Rules.groups(of: p).count, 3 * p.size + (p.cages?.count ?? 0))
    }

    func testPuzzlesWithCagesSurviveSaving() throws {
        let p = SumCages.generate(difficulty: .medium, seed: 7)
        let back = try JSONDecoder().decode(Puzzle.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back.cages, p.cages)
    }

    func testHintsLeadToTheEnd() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .sumCages, difficulty: difficulty, seed: 4)
            try followHints(p)
        }
    }
}

private func followHints(_ p: Puzzle, file: StaticString = #filePath, line: UInt = #line) throws {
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
