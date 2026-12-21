import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class NumberGridAccessibilityTests: XCTestCase {
    func testFutoshikiDescribesReciprocalInequalitiesOnBothCells() {
        let puzzle = Puzzle(kind: .futoshiki, difficulty: .easy, seed: 1, size: 4,
                            givens: [Int?](arrayLiteral: 1) + Array<Int?>(repeating: nil, count: 15),
                            solution: [1, 2, 3, 4, 2, 3, 4, 1, 3, 4, 1, 2, 4, 1, 2, 3],
                            inequalities: [Inequality(less: 0, greater: 4), Inequality(less: 0, greater: 1), Inequality(less: 4, greater: 5)])
        var session = GameSession(puzzle: puzzle)
        XCTAssertEqual(NumberGridAccessibility.label(for: 0, in: session, conflicts: []),
                       "Row 1, column 1, 1, given, less than row 1, column 2, less than row 2, column 1")
        XCTAssertEqual(NumberGridAccessibility.label(for: 1, in: session, conflicts: []),
                       "Row 1, column 2, empty, greater than row 1, column 1")
        session.toggleNote(2, at: 4)
        XCTAssertEqual(NumberGridAccessibility.label(for: 4, in: session, conflicts: []),
                       "Row 2, column 1, notes 2, greater than row 1, column 1, less than row 2, column 2")
        session.set(4, to: 1)
        XCTAssertEqual(NumberGridAccessibility.label(for: 4, in: session, conflicts: [4]),
                       "Row 2, column 1, 1, conflict, greater than row 1, column 1, less than row 2, column 2")
    }

    func testSudokuLabelRemainsConcise() {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 1)
        let session = GameSession(puzzle: puzzle)
        XCTAssertFalse(NumberGridAccessibility.label(for: 0, in: session, conflicts: []).contains("than row"))
    }
}
