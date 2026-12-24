import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalTinyPuzzleTests: XCTestCase {
    func testAllFourModesUseActualTinyBoardAndProjectionWithoutSolutionHistory() throws {
        for type in TinyPuzzle.allCases {
            var state = CanonicalTinyPractice()
            let begin = CanonicalWatchOperation(id: UUID(), expectedRevision: 0, expectedAttempt: nil, action: .begin(type, replace: false))
            XCTAssertTrue(try state.apply(begin, seed: 42, elapsed: 0).isEmpty)
            let initial = try XCTUnwrap(state.board)
            XCTAssertEqual(initial.type, type)
            XCTAssertEqual(initial.session.puzzle, type.generate(seed: 42))
            XCTAssertThrowsError(try state.apply(begin, seed: 42, elapsed: 0))
            let wrongAttempt = CanonicalWatchOperation(id: UUID(), expectedRevision: 1, expectedAttempt: UUID(), action: .tap(0))
            XCTAssertThrowsError(try state.apply(wrongAttempt, seed: 0, elapsed: 0))
            let replacement = CanonicalWatchOperation(id: UUID(), expectedRevision: 1, expectedAttempt: initial.attempt, action: .begin(.latin, replace: false))
            XCTAssertThrowsError(try state.apply(replacement, seed: 0, elapsed: 0))
            let invalid = CanonicalWatchOperation(id: UUID(), expectedRevision: 1, expectedAttempt: initial.attempt, action: .set(-1, 1))
            XCTAssertThrowsError(try state.apply(invalid, seed: 0, elapsed: 0))
            let puzzle = initial.session.puzzle
            var solves = Set<String>()
            for cell in puzzle.givens.indices where puzzle.givens[cell] == nil {
                if state.board?.session.completed == true { break }
                // The tiny Crown permits exactly this visible symbol set; a Queens
                // zero or nil is not required once the final queens are placed.
                let value = puzzle.solution[cell]
                guard state.board?.session.entries[cell] != value else { continue }
                let move = CanonicalWatchOperation(id: UUID(), expectedRevision: state.revision,
                    expectedAttempt: initial.attempt, action: .set(cell, value))
                solves.formUnion(try state.apply(move, seed: 0, elapsed: 1))
            }
            XCTAssertTrue(state.board?.session.completed == true, "\(type)")
            XCTAssertEqual(state.solved[type], 1)
            XCTAssertEqual(solves, ["watch-tiny-solve:\(initial.attempt.uuidString)"])
            let after = CanonicalWatchOperation(id: UUID(), expectedRevision: state.revision,
                expectedAttempt: initial.attempt, action: .undo)
            XCTAssertThrowsError(try state.apply(after, seed: 0, elapsed: 0))
            let projection = CanonicalTinyPresentation(state)
            let reply = CanonicalWatchReply.confirmed(client: UUID(), token: UUID(), operation: nil, practice: projection)
            let data = try JSONEncoder().encode(reply)
            XCTAssertEqual(try JSONDecoder().decode(CanonicalWatchReply.self, from: data), reply)
            let json = String(decoding: data, as: UTF8.self)
            XCTAssertFalse(json.contains("\"solution\""))
            XCTAssertFalse(json.contains("\"history\""))
        }
    }

    func testLeaseScopeTokenWriterAndNoUnboundedClock() throws {
        let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "player", environment: .internalTest)
        let state = try CanonicalState(scope: scope, snapshot: Data([1])).acquire(deviceID: UUID(), expectedRevision: 0)
        let writer = try XCTUnwrap(state.writer)
        let client = UUID(), token = UUID()
        let lease = CanonicalWatchLease(client: client, token: token, scope: scope, writer: writer)
        XCTAssertTrue(lease.authorizes(client: client, token: token, scope: scope, writer: writer))
        XCTAssertFalse(lease.authorizes(client: client, token: UUID(), scope: scope, writer: writer))
        XCTAssertFalse(lease.authorizes(client: UUID(), token: token, scope: scope, writer: writer))
        XCTAssertFalse(lease.authorizes(client: client, token: token, scope: .init(cloudUser: "cloud", gamePlayer: "other", environment: .internalTest), writer: writer))
        XCTAssertFalse(lease.authorizes(client: client, token: token, scope: scope, writer: nil))
        var practice = CanonicalTinyPractice()
        let start = CanonicalWatchOperation(id: UUID(), expectedRevision: 0, expectedAttempt: nil, action: .begin(.latin, replace: false))
        XCTAssertThrowsError(try practice.apply(start, seed: 1, elapsed: 16))
        _ = try practice.apply(start, seed: 1, elapsed: 0)
        let cell = try XCTUnwrap(practice.board?.session.puzzle.givens.firstIndex(where: { $0 == nil }))
        _ = try practice.apply(.init(id: UUID(), expectedRevision: 1, expectedAttempt: start.id, action: .tap(cell)), seed: 0, elapsed: 0)
        _ = try practice.apply(.init(id: UUID(), expectedRevision: 2, expectedAttempt: start.id, action: .checkpoint), seed: 0, elapsed: 5)
        XCTAssertEqual(practice.board?.session.elapsed, 5)
        _ = try practice.apply(.init(id: UUID(), expectedRevision: 3, expectedAttempt: start.id, action: .undo), seed: 0, elapsed: 1)
        XCTAssertEqual(practice.board?.session.undoCount, 1)
        XCTAssertEqual(practice.board?.session.undoPenaltySeconds, 0, "the latest entry is free")
    }
}
