import XCTest
@testable import PuzzleCore

final class CanonicalBoardActionTests: XCTestCase {
    func testReplayUsesEngineAndDoesNotAlterAcknowledgedBoard() throws {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
        let original = GameSession(puzzle: puzzle)
        let cell = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
        let placed = try CanonicalBoardAction.set(cell: cell, value: puzzle.solution[cell]).replay(on: original)
        XCTAssertNil(original.entries[cell])
        XCTAssertEqual(placed.entries[cell], puzzle.solution[cell])
        let undone = try CanonicalBoardAction.undo.replay(on: placed)
        XCTAssertNil(undone.entries[cell])
        XCTAssertEqual(undone.undoCount, 1)
        XCTAssertThrowsError(try CanonicalBoardAction.set(cell: -1, value: 1).replay(on: original))
        XCTAssertThrowsError(try CanonicalBoardAction.set(cell: cell, value: 999).replay(on: original))
        XCTAssertThrowsError(try CanonicalBoardAction.set(cell: cell, value: nil).replay(on: original))
    }

    func testCannotDirectlyEditMovePuzzle() throws {
        let puzzle = PuzzleGenerator.generate(kind: .pegSolitaire, difficulty: .beginner, seed: 42)
        let original = GameSession(puzzle: puzzle)
        XCTAssertThrowsError(try CanonicalBoardAction.set(cell: 0, value: 1).replay(on: original))
        let move = try XCTUnwrap(original.legalMoves.first)
        let result = try CanonicalBoardAction.move(move).replay(on: original)
        XCTAssertNotEqual(result.entries, original.entries)
    }

    func testHintAndCheckAreChargedAndCompletedBoardRejected() throws {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
        let original = GameSession(puzzle: puzzle)
        XCTAssertEqual(CanonicalBoardAction.hint.photonCost, TokenBank.perHint)
        XCTAssertEqual(CanonicalBoardAction.deepenHint.photonCost, 0)
        XCTAssertEqual(CanonicalBoardAction.check.photonCost, TokenBank.perCheck)
        let checked = try CanonicalBoardAction.check.replay(on: original)
        XCTAssertEqual(checked.checksUsed, 1)
        XCTAssertEqual(original.checksUsed, 0)
        let solved = GameSession.finished(puzzle)
        XCTAssertThrowsError(try CanonicalBoardAction.check.replay(on: solved))
    }
}
