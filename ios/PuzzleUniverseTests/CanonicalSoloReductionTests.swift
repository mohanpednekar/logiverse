import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class CanonicalSoloReductionTests: XCTestCase {
    let date = DayKey(year: 2027, month: 1, day: 4).date()

    private func snapshot(photons: Int = 10) throws -> Data {
        var save = SaveData()
        save.playerSeed = 42
        save.tokens = TokenBank(stored: photons, since: date)
        return try JSONEncoder().encode(save)
    }

    @MainActor
    func testActualAttemptDebitRestartAndSolveWorkInOneDetachedCandidate() throws {
        let initial = try snapshot()
        let attempt = UUID()
        let start = try ProgressStore.reduceCanonicalSolo(snapshot: initial,
            command: .start(.new(.sudoku, .beginner), seed: 42), operationID: attempt, trustedDate: date)
        let id = start.session.puzzle.id
        XCTAssertEqual(start.photonCost, 1)
        XCTAssertEqual(start.eventIDs, ["attempt:\(attempt.uuidString)", "debit:\(attempt.uuidString)"])
        let before = try JSONDecoder().decode(SaveData.self, from: initial)
        XCTAssertEqual(before.tokens?.stored, 10)
        let admitted = try JSONDecoder().decode(SaveData.self, from: start.snapshot)
        XCTAssertEqual(admitted.tokens?.stored, 9)
        XCTAssertEqual(admitted.canonicalAttemptIDs?[id], attempt)
        XCTAssertEqual(admitted.inProgress[id], start.session)
        XCTAssertEqual(admitted.stats[.sudoku]?.started, 1)

        let retry = UUID()
        let restarted = try ProgressStore.reduceCanonicalSolo(snapshot: start.snapshot,
            command: .restart(id: id, expectedAttempt: attempt), operationID: retry, trustedDate: date)
        let paidAgain = try JSONDecoder().decode(SaveData.self, from: restarted.snapshot)
        XCTAssertEqual(paidAgain.tokens?.stored, 8)
        XCTAssertEqual(paidAgain.canonicalAttemptIDs?[id], retry)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: restarted.snapshot,
            command: .restart(id: id, expectedAttempt: attempt), operationID: UUID(), trustedDate: date))

        var state = restarted
        let puzzle = start.session.puzzle
        for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
            state = try ProgressStore.reduceCanonicalSolo(snapshot: state.snapshot,
                command: .board(id: id, expectedAttempt: retry, action: .set(cell: cell, value: puzzle.solution[cell])),
                operationID: UUID(), trustedDate: date, activeElapsed: 1)
            if state.session.completed { break }
        }
        XCTAssertTrue(state.session.completed)
        XCTAssertTrue(state.eventIDs.contains("solve:\(retry.uuidString)"))
        let solved = try JSONDecoder().decode(SaveData.self, from: state.snapshot)
        XCTAssertEqual(solved.stats[.sudoku]?.solved, 1)
        XCTAssertEqual(solved.tokens?.stored, 8)
        XCTAssertNil(solved.inProgress[id])
        XCTAssertNil(solved.canonicalAttemptIDs?[id])
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: state.snapshot,
            command: .board(id: id, expectedAttempt: retry, action: .undo), operationID: UUID(), trustedDate: date))
    }

    @MainActor
    func testInvalidOrUnaffordableActionNeverDebitsOriginal() throws {
        let empty = try snapshot(photons: 0)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: empty,
            command: .start(.new(.sudoku, .beginner), seed: 42), operationID: UUID(), trustedDate: date))
        let data = try snapshot(photons: 1)
        let attempt = UUID()
        let start = try ProgressStore.reduceCanonicalSolo(snapshot: data,
            command: .start(.new(.sudoku, .beginner), seed: 42), operationID: attempt, trustedDate: date)
        let id = start.session.puzzle.id
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: start.snapshot,
            command: .board(id: id, expectedAttempt: attempt, action: .check), operationID: UUID(), trustedDate: date))
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: start.snapshot,
            command: .board(id: id, expectedAttempt: attempt, action: .set(cell: -1, value: 1)), operationID: UUID(), trustedDate: date))
        let still = try JSONDecoder().decode(SaveData.self, from: start.snapshot)
        XCTAssertEqual(still.tokens?.stored, 0)
        XCTAssertEqual(still.inProgress[id]?.checksUsed, 0)
        XCTAssertThrowsError(try ProgressStore.reduceCanonicalSolo(snapshot: start.snapshot,
            command: .restart(id: id, expectedAttempt: attempt), operationID: UUID(), trustedDate: date.addingTimeInterval(-1)))
    }
}
