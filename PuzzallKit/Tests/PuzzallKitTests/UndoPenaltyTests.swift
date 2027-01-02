import XCTest
@testable import PuzzallKit

final class UndoPenaltyTests: XCTestCase {
    private let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 11)

    private func empties(_ s: GameSession) -> [Int] { s.puzzle.givens.indices.filter { s.puzzle.givens[$0] == nil } }

    private func fill(_ s: inout GameSession, _ cell: Int) {
        XCTAssertTrue(s.set(cell, to: s.puzzle.solution[cell]))
    }

    func testTheLatestEntryIsFreeToTakeBack() {
        var s = GameSession(puzzle: puzzle)
        let cells = empties(s)
        fill(&s, cells[0])
        XCTAssertEqual(s.nextUndoPenaltySeconds, 0)
        XCTAssertEqual(s.editPenaltySeconds(cells[0], to: nil), 0)
        XCTAssertTrue(s.set(cells[0], to: nil))
        fill(&s, cells[0])
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 0)
        XCTAssertEqual(s.undoCount, 1)
    }

    func testEarlierEntriesAddMoreEachTimeAndANewMoveKeepsTheLevel() {
        var s = GameSession(puzzle: puzzle, legacyRacePenalty: true)
        let cells = empties(s)
        for cell in cells.prefix(4) { fill(&s, cell) }
        s.elapsed = 12
        XCTAssertEqual(s.editPenaltySeconds(cells[0], to: nil), 1)
        XCTAssertTrue(s.set(cells[0], to: nil))
        XCTAssertEqual(s.undoPenaltySeconds, 1)
        XCTAssertTrue(s.set(cells[1], to: nil))
        XCTAssertEqual(s.undoPenaltySeconds, 3)
        XCTAssertEqual(s.elapsed, 12)
        XCTAssertEqual(s.effectiveElapsed, 15)
        fill(&s, cells[4])
        XCTAssertEqual(s.nextUndoPenaltySeconds, 0, "the new move is free to take back")
        XCTAssertEqual(s.editPenaltySeconds(cells[2], to: nil), 3, "going back again carries on from where it was")
    }

    func testUndoIsTheSameAsErase() {
        var s = GameSession(puzzle: puzzle, legacyRacePenalty: true)
        let cells = empties(s)
        for cell in cells.prefix(3) { fill(&s, cell) }
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 0)
        XCTAssertEqual(s.nextUndoPenaltySeconds, 1)
        XCTAssertNotNil(s.undo())
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 3)
        XCTAssertNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 3)
    }

    func testTryingValuesOnTheCurrentCellIsFree() {
        var s = GameSession(puzzle: puzzle, legacyRacePenalty: true)
        let cells = empties(s)
        fill(&s, cells[0])
        for value in [1, 2, 3, nil, 4] where s.entries[cells[1]] != value { s.set(cells[1], to: value) }
        XCTAssertEqual(s.undoPenaltySeconds, 0)
        while s.entries[cells[1]] != nil || s.history.last?.cell == cells[1] { s.undo() }
        XCTAssertEqual(s.undoPenaltySeconds, 0, "every step on the current cell")
        XCTAssertEqual(s.nextUndoPenaltySeconds, 1, "going back a move")
    }

    func testNotesAndCrossesAddNothingAndCheckAsksFirst() {
        var s = GameSession(puzzle: puzzle)
        let cells = empties(s)
        s.toggleNote(1, at: cells[0])
        fill(&s, cells[1])
        XCTAssertNotNil(s.undo())
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 0)
        let wrong = puzzle.symbols.first { $0 != puzzle.solution[cells[0]] }!
        s.set(cells[0], to: wrong)
        fill(&s, cells[1])
        let found = s.check()
        XCTAssertEqual(found, CheckFinding(count: 1, seconds: 0))
        XCTAssertEqual(s.entries[cells[0]], wrong, "Check only reports")
        XCTAssertEqual(s.undoPenaltySeconds, 0)
        XCTAssertEqual(s.takeBackMistakes(), 1)
        XCTAssertEqual(s.undoPenaltySeconds, 0, "manual and Check corrections both add no time")
        XCTAssertEqual(s.takeBackMistakes(), 0, "one Check, one fix")

        var q = GameSession(puzzle: PuzzleGenerator.generate(kind: .queens, difficulty: .beginner, seed: 42))
        let squares = empties(q)
        q.set(squares[0], to: 1)
        q.set(squares[1], to: 1)
        q.set(squares[1], to: 0)
        XCTAssertEqual(q.editPenaltySeconds(squares[0], to: 0), 0, "passing a queen to reach a cross")
        XCTAssertEqual(q.editPenaltySeconds(squares[1], to: nil), 0)
        XCTAssertNotNil(q.undo())
        XCTAssertNotNil(q.undo())
        XCTAssertEqual(q.undoPenaltySeconds, 0, "undoing the square being tried")
    }

    func testAPaidCheckStaysOpenUntilTheBoardChanges() {
        var s = GameSession(puzzle: puzzle)
        let cells = empties(s)
        XCTAssertFalse(s.checkIsOpen)
        fill(&s, cells[0])
        XCTAssertNil(s.check())
        XCTAssertTrue(s.checkIsOpen)
        s.toggleNote(1, at: cells[1])
        XCTAssertTrue(s.checkIsOpen, "a note isn't a board change")
        XCTAssertEqual(s.checksUsed, 1)
        fill(&s, cells[1])
        XCTAssertFalse(s.checkIsOpen)
    }

    func testExpeditionsAreUntimed() {
        var s = GameSession(puzzle: puzzle, packLevel: PackLevelRef(packID: Expedition.packID(for: .sudoku), index: 0))
        XCTAssertFalse(s.isTimed)
        let cells = empties(s)
        for cell in cells.prefix(3) { fill(&s, cell) }
        XCTAssertEqual(s.editPenaltySeconds(cells[0], to: nil), 0)
        XCTAssertTrue(s.set(cells[0], to: nil))
        XCTAssertNotNil(s.undo())
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.undoPenaltySeconds, 0)
    }

    func testOnlyTheLatestMoveIsFreeToUndo() throws {
        var s = GameSession(puzzle: PuzzleGenerator.generate(kind: .pegSolitaire, difficulty: .beginner, seed: 42), legacyRacePenalty: true)
        s.make(try XCTUnwrap(s.legalMoves.first))
        s.make(try XCTUnwrap(s.legalMoves.first))
        XCTAssertEqual(s.nextUndoPenaltySeconds, 0)
        XCTAssertNotNil(s.undo())
        XCTAssertEqual(s.nextUndoPenaltySeconds, 1)
    }

    func testSoloAndNewFriendCorrectionsAreFreeWhileRealClockRuns() throws {
        let day = DayKey(year: 2027, month: 1, day: 4)
        for original in [GameSession(puzzle: puzzle), GameSession(puzzle: puzzle, dailyDay: day),
                         GameSession(puzzle: puzzle, packLevel: PackLevelRef(packID: Expedition.packID(for: .sudoku), index: 0))] {
            var s = original
            let cells = empties(s)
            for cell in cells.prefix(4) { fill(&s, cell) }
            s.elapsed = 12
            let wrong = puzzle.symbols.first { $0 != puzzle.solution[cells[0]] }!
            XCTAssertEqual(s.editPenaltySeconds(cells[0], to: wrong), 0)
            XCTAssertTrue(s.set(cells[0], to: wrong))
            XCTAssertEqual(s.editPenaltySeconds(cells[1], to: nil), 0)
            XCTAssertTrue(s.set(cells[1], to: nil))
            XCTAssertNotNil(s.undo())
            XCTAssertNotNil(s.undo())
            XCTAssertEqual(s.undoPenaltySeconds, 0)
            XCTAssertEqual(s.effectiveElapsed, 12)
            s.elapsed += 7
            XCTAssertEqual(s.effectiveElapsed, 19)
            let resumed = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
            XCTAssertEqual(resumed, s)
            XCTAssertGreaterThan(resumed.backtrackCount, 0)
            XCTAssertEqual(resumed.nextUndoPenaltySeconds, 0)
            XCTAssertEqual(resumed.effectiveElapsed, 19)
        }
    }

    func testNewWeeklyFixedRateForEachRankAndHistoricUnchanged() throws {
        let week = LeagueWeek(containing: WeeklyLeaguePolicy.fixedCorrectionMonday)
        let tiers = [1,1,1,1,2,2,2,3,3,4]
        for (league, fee) in zip(League.allCases, tiers) {
            for version in [4,5,6,7] {
                // Formula unit witness uses the same actual generated Sudoku at every rank.
                let slot = WeeklyLeaguePolicy.Slot(number: 1, family: .sudoku, tier: .solar, releasedOn: week.monday)
                let attempt = WeeklyLeagueAttempt(week: week, league: league, slot: slot, ordinal: 1, playerKey: 7,
                    version: version, generatorVersion: 1, puzzle: puzzle, reference: LeagueScoring.reference(for: puzzle))
                var s = GameSession(puzzle: puzzle, leagueAttempt: .init(scored: .init(weekly: attempt)))
                let fixed = version >= 6
                XCTAssertEqual(s.usesFixedLeagueCorrections, fixed)
                let cells = empties(s)
                for cell in cells.prefix(4) { fill(&s, cell) }
                let wrong = puzzle.symbols.first { $0 != puzzle.solution[cells[0]] }!
                XCTAssertEqual(s.editPenaltySeconds(cells[0], to: wrong), fee)
                XCTAssertTrue(s.set(cells[0], to: wrong))
                XCTAssertEqual(s.editPenaltySeconds(cells[1], to: nil), fixed ? fee : fee * 2)
                XCTAssertTrue(s.set(cells[1], to: nil))
                XCTAssertEqual(s.undoPenaltySeconds, Double(fixed ? fee * 2 : fee * 3))
                s.elapsed = 30
                XCTAssertEqual(s.effectiveElapsed, 30 + s.undoPenaltySeconds)
                s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
                fill(&s, cells[4])
                XCTAssertEqual(s.nextUndoPenaltySeconds, 0, "latest entry remains free")
                XCTAssertNotNil(s.undo())
                XCTAssertEqual(s.undoPenaltySeconds, Double(fixed ? fee * 2 : fee * 3))
                XCTAssertEqual(s.editPenaltySeconds(cells[2], to: nil), fixed ? fee : fee * 3)
                XCTAssertNil(s.nextHint)
                XCTAssertNil(s.check())
            }
        }
    }

    func testFourLeagueBandsAndFreezeAcrossEncoding() throws {
        let multipliers = [1,1,1,1,2,2,2,3,3,4]
        let day = DayKey(year: 2027, month: 1, day: 4)
        for (league, multiplier) in zip(League.allCases, multipliers) {
            var s = GameSession(puzzle: puzzle, leagueAttempt: LeagueAttempt(day: day, number: 1, league: league))
            let cells = empties(s)
            for cell in cells.prefix(3) { fill(&s, cell) }
            s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
            XCTAssertNotNil(s.undo())
            XCTAssertEqual(s.undoPenaltySeconds, 0)
            XCTAssertEqual(s.nextUndoPenaltySeconds, multiplier)
            XCTAssertNotNil(s.undo())
            XCTAssertNotNil(s.undo())
            XCTAssertEqual(s.undoPenaltySeconds, Double(3 * multiplier))
        }
    }

    func testAStrokeCountsOnceAndLegacyLeagueStaysFrozen() throws {
        let day = DayKey(year: 2026, month: 12, day: 23)
        var s = GameSession(puzzle: puzzle, leagueAttempt: LeagueAttempt(day: day, number: 1))
        s.identifyLegacyUndoLeague(.singularity)
        let cells = empties(s)
        for cell in cells.prefix(4) { fill(&s, cell) }
        s.beginBatch()
        for cell in cells.prefix(2) { XCTAssertTrue(s.set(cell, to: nil)) }
        s.endBatch()
        XCTAssertEqual(s.undoPenaltySeconds, 4)
        s = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
        s.identifyLegacyUndoLeague(.asteroid) // stale/current state cannot replace it
        XCTAssertTrue(s.set(cells[2], to: nil))
        XCTAssertEqual(s.undoPenaltySeconds, 12)
    }

    func testResumeAndRestart() throws {
        var s = GameSession(puzzle: puzzle)
        fill(&s, empties(s)[0])
        XCTAssertNotNil(s.undo())
        XCTAssertTrue(ClockStart.isRunning(s))
        XCTAssertEqual(GameSession(puzzle: puzzle).nextUndoPenaltySeconds, 0)
    }

    func testOldSaveKeepsTheTimeItHadAdded() throws {
        var s = GameSession(puzzle: puzzle)
        fill(&s, empties(s)[0])
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        json["manualUndoCount"] = 4
        json.removeValue(forKey: "takeBackCount")
        var restored = try JSONDecoder().decode(GameSession.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.undoPenaltySeconds, 0, "ordinary old saves no longer carry correction fees")
        restored.identifyLegacyRacePenalty()
        XCTAssertEqual(restored.undoPenaltySeconds, 6, "a v1 race must preserve its original scoring")
    }

    func testOldSaveMissingUndoFields() throws {
        var old = GameSession(puzzle: puzzle)
        old.elapsed = 42
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "manualUndoCount")
        json.removeValue(forKey: "frozenUndoMultiplier")
        let restored = try JSONDecoder().decode(GameSession.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.effectiveElapsed, 42)
        XCTAssertEqual(restored.nextUndoPenaltySeconds, 0)
    }

    func testLeagueWallClockCannotAbsorbPenalty() throws {
        let day = DayKey(year: 2027, month: 1, day: 4)
        var state = LeagueState()
        state.join(today: day)
        let attempt = try XCTUnwrap(state.startAttempt(today: day))
        state.markOpened(attempt, at: 100)
        XCTAssertTrue(state.recordSolve(attempt, at: 160, played: 10, aided: false, today: day, undoPenalty: 6))
        XCTAssertEqual(state.day(day).bestSeconds, 66)
    }
}
