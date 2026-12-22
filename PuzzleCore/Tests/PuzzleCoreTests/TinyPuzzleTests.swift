import XCTest
@testable import PuzzleCore

final class TinyPuzzleTests: XCTestCase {
    func testValidatedDeterministicTinyBoardsAndPlayableSolution() throws {
        for type in TinyPuzzle.allCases {
            for seed in UInt64(1)...128 {
                let puzzle = type.generate(seed: seed)
                XCTAssertEqual(puzzle, type.generate(seed: seed))
                XCTAssertEqual(puzzle.size, type.size)
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
                let empty = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
                XCTAssertGreaterThan(empty.count, 0)
                var session = GameSession(puzzle: puzzle)
                let given = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 != nil }))
                XCTAssertFalse(type.tap(given, session: &session))
                XCTAssertFalse(type.tap(-1, session: &session))
                let first = try XCTUnwrap(empty.first)
                XCTAssertTrue(type.tap(first, session: &session))
                XCTAssertEqual(session.entries[first], 1)
                XCTAssertEqual(session.undo(), first)
                XCTAssertNil(session.entries[first])
                for cell in empty where type != .queens || puzzle.solution[cell] == 1 {
                    for _ in 0..<type.symbols.count where session.entries[cell] != puzzle.solution[cell] {
                        XCTAssertTrue(type.tap(cell, session: &session))
                    }
                }
                XCTAssertTrue(session.completed)
                let data = try JSONEncoder().encode(session)
                XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: data), session)
            }
        }
    }

    func testWatchOnlyTypesUseCheckedBoardsAndCountProgress() throws {
        XCTAssertEqual(TinyPuzzle.allCases.map(\.size), [3, 4, 3, 5])
        for type in TinyPuzzle.allCases {
            XCTAssertNil(type.symbols[0], "\(type) starts from empty")
            XCTAssertEqual(type.symbols.count, Set(type.symbols.map { $0 ?? -1 }).count)
        }
        XCTAssertFalse(TinyPuzzle.queens.title.lowercased() == "queens", "never the bare word Queens")

        let magic = TinyPuzzle.magic.generate(seed: 7)
        XCTAssertEqual(magic.kind, .magicSquare)
        XCTAssertTrue(magic.givens.contains(nil))
        XCTAssertTrue(MagicSquare.isValidSolution(n: 3, magic.solution))

        let queens = TinyPuzzle.queens.generate(seed: 7)
        XCTAssertEqual(queens.kind, .queens)
        XCTAssertEqual(queens.solution.filter { $0 == 1 }.count, 5)
        var session = GameSession(puzzle: queens)
        let placed = queens.givens.filter { $0 == 1 }.count
        XCTAssertEqual(TinyPuzzle.queens.progress(session).done, placed)
        XCTAssertEqual(TinyPuzzle.queens.progress(session).total, 5)
        // A cross is a note, not a queen, so it doesn't count as progress.
        // A square outside the answer, so the queen placed there can never finish the board.
        let open = try XCTUnwrap(queens.givens.indices.first { queens.givens[$0] == nil && queens.solution[$0] == 0 })
        XCTAssertTrue(TinyPuzzle.queens.tap(open, session: &session))
        XCTAssertTrue(TinyPuzzle.queens.tap(open, session: &session))
        XCTAssertEqual(session.entries[open], 0)
        XCTAssertEqual(TinyPuzzle.queens.progress(session).done, placed)
    }

    func testPhoneSizesAreUnchanged() {
        XCTAssertEqual(PuzzleGenerator.generate(kind: .queens, difficulty: .easy, seed: 1).size, 6)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .magicSquare, difficulty: .easy, seed: 1).size, 3)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 1).size, 5)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .takuzu, difficulty: .easy, seed: 1).size, 6)
    }
}
