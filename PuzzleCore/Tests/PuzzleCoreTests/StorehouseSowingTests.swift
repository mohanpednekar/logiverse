import XCTest
@testable import PuzzleCore

/// Storehouse sowing on two rows.
final class StorehouseSowingTests: XCTestCase {
    func testPathRunsAlongYourRowIntoTheStoreThenBackAlongTheTop() {
        // Three pits a row on a 4×4 grid: top row 0, 1, 2; your row 4, 5, 6; store at 7.
        XCTAssertEqual(StorehouseSowing.path(4), [7, 2, 1, 0, 4, 5, 6])
        XCTAssertEqual(StorehouseSowing.opposite(4, k: 3), 3) // your first pit faces the top-left pit
        XCTAssertEqual(StorehouseSowing.opposite(6, k: 3), 1) // your last pit faces the top-right pit
    }

    func testSowingRules() {
        // Path order: [store, top-right, top-middle, top-left, your-left, your-middle, your-right].
        // Into the store: your right pit with one seed.
        XCTAssertEqual(StorehouseSowing.sow([0, 0, 0, 0, 0, 0, 1], from: 6), [1, 0, 0, 0, 0, 0, 0])
        // The top row can't be sown.
        XCTAssertNil(StorehouseSowing.sow([0, 1, 0, 0, 0, 0, 0], from: 1))
        // An empty pit on your row captures the pit across.
        // Your left pit with one seed lands in your empty middle pit, which faces the top middle (2 seeds).
        XCTAssertEqual(StorehouseSowing.sow([0, 0, 2, 0, 1, 0, 0], from: 4), [3, 0, 0, 0, 0, 0, 0])
        // A pit with seeds carries the sowing on.
        // Your middle pit (1) lands on your right pit (1): lift 2, into the store and the top-right.
        XCTAssertEqual(StorehouseSowing.sow([0, 0, 0, 0, 0, 1, 1], from: 5), [1, 1, 0, 0, 0, 0, 0])
        // An empty top pit just ends it.
        XCTAssertEqual(StorehouseSowing.sow([0, 0, 0, 0, 0, 0, 2], from: 6), [1, 1, 0, 0, 0, 0, 0])
    }

    func testGeneratedBoardsCanBeFinishedWithinTheLimit() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...12 {
                let p = StorehouseSowing.generate(difficulty: difficulty, seed: seed)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                let plan = StorehouseSowing.solve(p, entries: p.startEntries, budget: StorehouseSowing.limit(p))
                XCTAssertNotNil(plan)
                var s = GameSession(puzzle: p)
                for move in plan ?? [] { XCTAssertTrue(s.make(move)) }
                XCTAssertTrue(s.completed, "\(difficulty) \(seed)")
                XCTAssertEqual(s.progress, 1)
            }
        }
    }

    func testHintsCheckAndRunningOut() throws {
        let p = PuzzleGenerator.generate(kind: .storehouseSowing, difficulty: .hard, seed: 4)
        var s = GameSession(puzzle: p)
        let hint = try XCTUnwrap(s.nextHint)
        XCTAssertEqual(hint.step, .sowing)
        XCTAssertEqual(s.entries, p.startEntries, "a hint never sows")
        let next = try XCTUnwrap(MoveRules.nextMove(in: p, entries: s.entries, movesMade: 0))
        XCTAssertTrue(hint.focus.contains(next.from))
        // Use up the sowings without finishing, then Check steps back.
        while !s.isStuck, let move = s.legalMoves.last { s.make(move) }
        if !s.completed {
            XCTAssertTrue(s.isStuck)
            XCTAssertGreaterThan(s.clearMistakes(), 0)
            XCTAssertTrue(s.canStillFinish)
        }
    }
}
