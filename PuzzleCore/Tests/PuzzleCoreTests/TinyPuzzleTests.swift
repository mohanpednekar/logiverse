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
                for cell in empty {
                    for _ in 0..<4 where session.entries[cell] != puzzle.solution[cell] {
                        XCTAssertTrue(type.tap(cell, session: &session))
                    }
                }
                XCTAssertTrue(session.completed)
                let data = try JSONEncoder().encode(session)
                XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: data), session)
            }
        }
    }

    func testPhoneSizesAreUnchanged() {
        XCTAssertEqual(PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 1).size, 5)
        XCTAssertEqual(PuzzleGenerator.generate(kind: .takuzu, difficulty: .easy, seed: 1).size, 6)
    }
}
