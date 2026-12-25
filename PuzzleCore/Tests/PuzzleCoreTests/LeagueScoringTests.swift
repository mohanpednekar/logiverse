import XCTest
@testable import PuzzleCore

final class LeagueScoringTests: XCTestCase {
    func testCountedSlotsAndSharedTieRank() {
        XCTAssertEqual(League.allCases.map(LeagueScoring.dailySlots), [5,5,5,5,5,5,5,5,5,6])
        XCTAssertEqual(League.allCases.map(LeagueScoring.countedSlots), [1,2,2,3,3,4,4,5,5,6])
        XCTAssertEqual(LeagueScoring.dailyTotal([500,400,300,200,100], in: .comet), 900)
        XCTAssertEqual(LeagueScoring.dailyTotal([], in: .singularity), 0)
        XCTAssertEqual(LeagueScoring.rank(score: 100, among: [500,100,100,50]), 2)
        // Two tied scores (e.g. players A and B) produce the same rank and movement.
        let scores = [500, 100, 100, 50]
        let aRivals = scores.enumerated().filter { $0.offset != 1 }.map(\.element)
        let bRivals = scores.enumerated().filter { $0.offset != 2 }.map(\.element)
        XCTAssertEqual(LeagueScoring.rank(score: scores[1], among: aRivals), 2)
        XCTAssertEqual(LeagueScoring.rank(score: scores[2], among: bRivals), 2)
        XCTAssertEqual(LeagueScoring.destination(score: scores[1], among: aRivals, in: .planet),
                       LeagueScoring.destination(score: scores[2], among: bRivals, in: .planet))
    }

    func testReferenceTimeAndMoveScoringWithBoundedPrecision() {
        let time = LeagueScoring.Reference(milliseconds: 120_000)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: 120, meaningfulMoves: nil), 10_000)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: 60, meaningfulMoves: nil), 20_000)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: 240, meaningfulMoves: nil), 5_000)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: .nan, meaningfulMoves: nil), 0)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: 0, meaningfulMoves: nil), 0)
        XCTAssertEqual(LeagueScoring.score(reference: time, elapsed: 1, meaningfulMoves: nil), LeagueScoring.maximumPuzzleScore)
        let move = LeagueScoring.Reference(milliseconds: 120_000, moves: 10)
        XCTAssertEqual(LeagueScoring.score(reference: move, elapsed: 120, meaningfulMoves: 10), 10_000)
        XCTAssertEqual(LeagueScoring.score(reference: move, elapsed: 60, meaningfulMoves: 20), 17_000)
        XCTAssertEqual(LeagueScoring.score(reference: move, elapsed: 120, meaningfulMoves: nil), 0)
    }

    func testFiveDescriptorsAndSingularityWildcardOnlyAfterFiveSolves() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let first = LeagueScoring.challenges(on: day, league: .singularity)
        XCTAssertEqual(first.count, 5)
        XCTAssertEqual(Set(first.map(\.kind)).count, 5)
        XCTAssertTrue(first.allSatisfy { $0.difficulty == .expert })
        XCTAssertEqual(LeagueScoring.challenges(on: day, league: .singularity, completedSlots: [1,2,3,4,6]), first)
        let full = LeagueScoring.challenges(on: day, league: .singularity, completedSlots: Set(1...5))
        XCTAssertEqual(Array(full.prefix(5)), first)
        XCTAssertEqual(full.count, 6)
        let wildcard = try XCTUnwrap(full.last)
        let key = try XCTUnwrap(LeagueScoring.playerKey(for: "player-a"))
        XCTAssertNil(LeagueScoring.Attempt(day: day, league: .singularity, challenge: wildcard, playerKey: key))
        XCTAssertNotNil(LeagueScoring.Attempt(day: day, league: .singularity, challenge: wildcard, playerKey: key, completedSlots: Set(1...5)))
        XCTAssertNil(LeagueScoring.playerKey(for: ""))
    }

    func testStablePersonalVariantsAndRealReference() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let descriptor = try XCTUnwrap(LeagueScoring.challenges(on: day, league: .asteroid).first)
        let a = try XCTUnwrap(LeagueScoring.playerKey(for: "player-a"))
        let b = try XCTUnwrap(LeagueScoring.playerKey(for: "player-b"))
        let first = try XCTUnwrap(LeagueScoring.Attempt(day: day, league: .asteroid, challenge: descriptor, playerKey: a))
        let other = try XCTUnwrap(LeagueScoring.Attempt(day: day, league: .asteroid, challenge: descriptor, playerKey: b))
        XCTAssertNotEqual(first.seed, other.seed)
        let puzzle = first.puzzle()
        XCTAssertEqual(puzzle, first.puzzle())
        XCTAssertEqual(puzzle.id, first.puzzleID)
        XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
        XCTAssertTrue(PuzzleValidator.validate(other.puzzle()).isValid)
        let ref = LeagueScoring.reference(for: puzzle)
        XCTAssertEqual(ref, LeagueScoring.reference(for: puzzle))
        XCTAssertEqual(LeagueScoring.score(reference: ref, elapsed: ref.seconds, meaningfulMoves: ref.moves), 10_000)
    }
    func testDayLedgerCannotRetryOrRevealWildcardPrematurely() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let start = Double(day.dayNumber * 86_400 + 600)
        let key = try XCTUnwrap(LeagueScoring.playerKey(for: "local-preview-player"))
        var ledger = ScoredLeagueDay(day: day, league: .singularity, playerKey: key)
        let first = try XCTUnwrap(ledger.descriptors.first)
        let attempt = try XCTUnwrap(ledger.start(first, at: start))
        XCTAssertEqual(ledger.elapsed(attempt, at: start + 55), 55)
        XCTAssertNil(ledger.start(ledger.descriptors[1], at: start + 20))
        XCTAssertTrue(ledger.abandon(attempt))
        XCTAssertNil(ledger.start(first, at: start + 60), "no ranked retry")
        XCTAssertEqual(ledger.descriptors.count, 5)
        XCTAssertNil(ledger.finish(attempt, session: .finished(attempt.puzzle()), at: start + 80))
        XCTAssertEqual(ledger.total, 0)
        XCTAssertEqual(try JSONDecoder().decode(ScoredLeagueDay.self, from: JSONEncoder().encode(ledger)), ledger)
    }

    func testAllFiveRealSolvesRevealSixthAndRankUsesOnlyScores() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let start = Double(day.dayNumber * 86_400 + 600)
        let key = try XCTUnwrap(LeagueScoring.playerKey(for: "player-a"))
        var ledger = ScoredLeagueDay(day: day, league: .singularity, playerKey: key)
        var now = start
        for descriptor in ledger.descriptors.reversed() {
            let attempt = try XCTUnwrap(ledger.start(descriptor, at: now))
            var solved = GameSession.finished(attempt.puzzle())
            XCTAssertTrue(solved.completed)
            let reference = LeagueScoring.reference(for: solved.puzzle)
            solved.elapsed = reference.seconds
            XCTAssertNil(ledger.finish(attempt, session: solved, at: Double((day.dayNumber + 1) * 86_400)))
            let result = try XCTUnwrap(ledger.finish(attempt, session: solved, at: now + reference.seconds))
            XCTAssertEqual(result.score, 10_000)
            XCTAssertNil(ledger.finish(attempt, session: solved, at: now + reference.seconds))
            now += reference.seconds + 10
        }
        XCTAssertEqual(ledger.total, 50_000)
        XCTAssertEqual(ledger.descriptors.count, 6)
        let wildcard = try XCTUnwrap(ledger.descriptors.last)
        let sixth = try XCTUnwrap(ledger.start(wildcard, at: now))
        let reference = LeagueScoring.reference(for: sixth.puzzle())
        XCTAssertGreaterThan(reference.milliseconds, 0)
    }

    func testMoveCounterKeepsSuccessfullyExecutedMovesAfterUndo() throws {
        let puzzle = PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .beginner, seed: 842)
        var session = GameSession(puzzle: puzzle)
        let first = try XCTUnwrap(session.legalMoves.first)
        XCTAssertTrue(session.make(first))
        XCTAssertEqual(session.meaningfulMovesMade, 1)
        XCTAssertNotNil(session.undo())
        XCTAssertEqual(session.movesMade, 0)
        XCTAssertEqual(session.meaningfulMovesMade, 1)
        XCTAssertTrue(session.make(first))
        XCTAssertEqual(session.meaningfulMovesMade, 2)
    }

}

extension LeagueScoringTests {
    func testPreviewLeagueWeekAndMigrationKeepScoresIsolated() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        var legacy = LeagueState()
        legacy.join(today: day)
        legacy.devUseTenLeagues()
        let original = legacy
        var preview = legacy
        preview.devUseScoredLeagues(today: day, playerKey: 42)
        XCTAssertEqual(preview.rulesVersion, .scored)
        XCTAssertEqual(preview.triesPerDay, 5)
        XCTAssertFalse(preview.hasJoined)
        let attempt = try XCTUnwrap(preview.nextAttempt(today: day))
        let start = Double(day.dayNumber) * 86_400 + 100
        XCTAssertTrue(preview.startScoredAttempt(attempt, today: day, at: start))
        XCTAssertFalse(preview.startScoredAttempt(attempt, today: day, at: start))
        XCTAssertTrue(preview.abandonScoredAttempt(attempt))
        XCTAssertFalse(preview.startScoredAttempt(attempt, today: day, at: start))
        XCTAssertEqual(preview.scoredWeek?.total, 0)
        XCTAssertEqual(try JSONDecoder().decode(LeagueState.self, from: JSONEncoder().encode(preview)), preview)
        XCTAssertEqual(legacy, original)
        XCTAssertNil(legacy.scoredWeek)
        XCTAssertTrue(preview.settle(today: day.offset(by: 7)).isEmpty)
        XCTAssertEqual(preview.week, LeagueWeek(containing: day))
        XCTAssertTrue(preview.settle(today: day.offset(by: 7), scoredPreview: true).isEmpty)
        XCTAssertEqual(preview.week, LeagueWeek(containing: day.offset(by: 7)))
        preview.devSetLeague(.singularity)
        XCTAssertEqual(preview.scoredWeek?.league, .singularity)
        XCTAssertEqual(preview.triesPerDay, 6)
    }
}

extension LeagueScoringTests {
    func testNoLegacyBoardOrUnplayedWeekMayPublishV3() {
        let day = DayKey(year: 2026, month: 12, day: 28)
        let ledger = ScoredLeagueWeek(week: LeagueWeek(containing: day), league: .asteroid, playerKey: 42)
        XCTAssertNil(ScoredLeaguePublication(ledger: ledger, verifiedBoardID: "old-time-board"))
        XCTAssertNil(ScoredLeaguePublication(ledger: ledger, verifiedBoardID: "logiverse.internal.league.score.v3.1"))
        XCTAssertEqual(ScoredLeaguePublication.maximumScore(in: .singularity), 4_200_000)
    }
}

extension LeagueScoringTests {
    func testV3PublicationUsesOnlyHigherScoresAndVerifiedFullPopulation() throws {
        let day = DayKey(year: 2026, month: 12, day: 28)
        var ledger = ScoredLeagueWeek(week: LeagueWeek(containing: day), league: .asteroid, playerKey: 42)
        let challenge = try XCTUnwrap(ledger.day(day).descriptors.first)
        let start = Double(day.dayNumber) * 86_400 + 100
        let attempt = try XCTUnwrap(ledger.start(challenge, day: day, at: start))
        var session = GameSession.finished(attempt.puzzle())
        let reference = LeagueScoring.reference(for: session.puzzle)
        session.elapsed = reference.seconds
        XCTAssertNotNil(ledger.finish(attempt, session: session, at: start + reference.seconds))
        let pub = try XCTUnwrap(ScoredLeaguePublication(ledger: ledger, verifiedBoardID: "logiverse.internal.league.score.v3.1"))
        let occurrence = pub.occurrence
        let during = occurrence.start.addingTimeInterval(300)
        func entry(_ player: UInt64, _ score: Int) -> ScoredLeaguePublication.Entry {
            .init(playerKey: player, score: score, occurrence: occurrence)
        }
        XCTAssertEqual(pub.decision(observed: occurrence, date: during, entry: entry(42, pub.score - 1)), .submit)
        XCTAssertEqual(pub.decision(observed: occurrence, date: during, entry: entry(42, pub.score)), .confirmed)
        XCTAssertEqual(pub.decision(observed: occurrence, date: during, entry: entry(42, pub.score + 1)), .refuse)
        XCTAssertEqual(pub.decision(observed: occurrence, date: during, entry: entry(43, pub.score)), .refuse)
        let scores = [entry(42, pub.score), entry(43, pub.score), entry(44, pub.score + 1), entry(45, pub.score - 1)]
        XCTAssertNil(pub.closedRank(observed: occurrence, date: during, population: 4, entries: scores))
        XCTAssertNil(pub.closedRank(observed: occurrence, date: occurrence.end, population: 5, entries: scores))
        XCTAssertNil(pub.closedRank(observed: occurrence, date: occurrence.end, population: 4, entries: scores + [scores[0]]))
        XCTAssertEqual(pub.closedRank(observed: occurrence, date: occurrence.end, population: 4, entries: scores), 2)
    }
}
