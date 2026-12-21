import XCTest
@testable import PuzzleCore

final class MazeTests: XCTestCase {
    func testGeneratedMazesArePerfectWithOneRoute() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...20 {
                let p = PuzzleGenerator.generateUnchecked(kind: .maze, difficulty: difficulty, seed: seed)
                guard let layout = p.layout else {
                    XCTFail("\(difficulty) \(seed) has no layout")
                    continue
                }
                XCTAssertEqual(p.size, Maze.size(for: difficulty))
                XCTAssertTrue(Maze.isWellFormed(n: p.size, layout: layout), "\(difficulty) \(seed)")
                XCTAssertEqual(Maze.countRoutes(n: p.size, layout: layout), 1)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                // The entrance and exit are the only givens, and both lie on the path.
                let givens = (0..<p.cellCount).filter { p.givens[$0] != nil }
                XCTAssertEqual(Set(givens), Set(Maze.openings(n: p.size, layout: layout)))
                XCTAssertTrue(givens.allSatisfy { p.solution[$0] == 1 })
            }
        }
    }

    func testValidatorRejectsLoopsAndSealedExits() throws {
        let p = PuzzleGenerator.generate(kind: .maze, difficulty: .easy, seed: 4)
        var layout = try XCTUnwrap(p.layout)
        let n = p.size
        // Knock out one internal wall that is still standing: that makes a loop.
        let cell = try XCTUnwrap((0..<(n * (n - 1))).first { layout[$0] & Maze.south == 0 })
        layout[cell] |= Maze.south
        layout[cell + n] |= Maze.north
        XCTAssertEqual(Maze.countRoutes(n: n, layout: layout), 2)
        let looped = Puzzle(kind: .maze, difficulty: .easy, seed: 4, size: n, givens: p.givens,
                            solution: p.solution, layout: layout)
        XCTAssertFalse(PuzzleValidator.validate(looped).isValid)

        // A one-sided wall is malformed.
        var broken = try XCTUnwrap(p.layout)
        let open = try XCTUnwrap((0..<(n * n)).first { $0 % n < n - 1 && broken[$0] & Maze.east != 0 })
        broken[open + 1] &= ~Maze.west
        XCTAssertFalse(Maze.isWellFormed(n: n, layout: broken))
        XCTAssertEqual(Maze.countRoutes(n: n, layout: broken), 0)
    }

    func testBranchesAreConflictsAndTheRouteSolves() throws {
        let p = PuzzleGenerator.generate(kind: .maze, difficulty: .medium, seed: 9)
        let layout = try XCTUnwrap(p.layout)
        var s = GameSession(puzzle: p)
        let path = (0..<p.cellCount).filter { p.solution[$0] == 1 && p.givens[$0] == nil }
        for cell in path { s.set(cell, to: 1) }
        XCTAssertTrue(s.completed)
        XCTAssertTrue(s.conflicts.isEmpty)
        XCTAssertTrue(s.completedGroups.isEmpty, "a maze has no lines to complete")

        // A side passage off the path, marked, makes a three-way junction.
        var t = GameSession(puzzle: p)
        let onPath = (0..<p.cellCount).filter { p.solution[$0] == 1 }
        let junction = try XCTUnwrap(onPath.first { cell in
            Maze.neighbors(cell, n: p.size, layout: layout).contains { p.solution[$0] == 0 }
        })
        let side = try XCTUnwrap(Maze.neighbors(junction, n: p.size, layout: layout).first { p.solution[$0] == 0 })
        t.set(side, to: 1)
        for cell in path { t.set(cell, to: 1) }
        XCTAssertTrue(t.conflicts.contains(junction))
        XCTAssertFalse(t.completed)

        // A hint points at the wrong mark and leaves the path alone.
        let before = t.entries
        let hint = try XCTUnwrap(t.nextHint)
        XCTAssertEqual(hint.step, .mistake)
        XCTAssertEqual(hint.focus, [side])
        XCTAssertEqual(t.entries, before)
        t.set(side, to: nil)
        XCTAssertEqual(t.clearMistakes(), 0)
    }
}
