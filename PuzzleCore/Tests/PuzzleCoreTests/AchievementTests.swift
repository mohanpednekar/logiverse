import XCTest
@testable import PuzzleCore

final class AchievementTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let context = AchievementContext(kinds: [.sudoku, .takuzu], worldPackIDs: ["alpha", "beta"])

    private func solve(_ kind: PuzzleKind = .sudoku, _ difficulty: Difficulty = .medium, seconds: TimeInterval = 300,
                       typical: TimeInterval = 300, hour: Int = 12, minute: Int = 0, hints: Int = 0, checks: Int = 0,
                       mistakes: Int = 1, level: PackLevelRef? = nil) -> AchievementEvent {
        .solved(AchievementSolve(kind: kind, difficulty: difficulty, seconds: seconds, typicalSeconds: typical,
                                 hour: hour, minute: minute, hints: hints, checks: checks, mistakes: mistakes,
                                 packLevel: level))
    }

    private func day(_ m: Int, _ d: Int) -> DayKey { DayKey(year: 2027, month: m, day: d) }

    func testIdsAreStableAndEveryAchievementIsDescribedOnce() {
        XCTAssertEqual(AchievementID.allCases.map(\.rawValue), [
            "firstLight", "liftoff", "polymath", "cartographer", "unaided", "clockwork", "nightOwl", "earlyBird",
            "steadyOrbit", "promoted", "eventHorizon", "planetaryAlignment", "lightYear", "notRocketScience",
            "piInTheSky", "houstonNoProblem", "gravityAssist", "escapeVelocity", "retrograde", "spacedOut",
            "reEntry", "multiverse",
        ])
        XCTAssertEqual(Achievements.all.map(\.id), AchievementID.allCases)
        XCTAssertEqual(Set(Achievements.all.map(\.title)).count, Achievements.all.count)
        XCTAssertEqual(Achievements.info(.piInTheSky).gameCenterID, "logiverse.achievement.piInTheSky")
    }

    func testFirstSolveEarnsFirstLightOnce() {
        var progress = AchievementProgress()
        XCTAssertEqual(progress.record(solve(), at: date, context: context), [.firstLight])
        XCTAssertEqual(progress.record(solve(), at: date, context: context), [])
        XCTAssertEqual(progress.earnedDate(.firstLight), date)
    }

    func testPolymathAndMultiverseNeedTheWholeSet() {
        var progress = AchievementProgress()
        progress.record(solve(.sudoku, level: PackLevelRef(packID: "alpha", index: 0)), at: date, context: context)
        // A later level of a pack doesn't count as its first.
        XCTAssertFalse(progress.record(solve(.takuzu, level: PackLevelRef(packID: "beta", index: 1)), at: date,
                                       context: context).contains(.multiverse))
        XCTAssertTrue(progress.isEarned(.polymath))
        XCTAssertEqual(progress.record(solve(.takuzu, level: PackLevelRef(packID: "beta", index: 0)), at: date,
                                       context: context), [.multiverse])
    }

    func testClockHabits() {
        var progress = AchievementProgress()
        XCTAssertTrue(progress.record(solve(hour: 2), at: date, context: context).contains(.nightOwl))
        XCTAssertTrue(progress.record(solve(hour: 5), at: date, context: context).contains(.earlyBird))
        XCTAssertFalse(progress.record(solve(hour: 3, minute: 15), at: date, context: context).contains(.piInTheSky))
        XCTAssertTrue(progress.record(solve(hour: 15, minute: 14), at: date, context: context).contains(.piInTheSky))
        // Habit achievements count Lunar too.
        var easy = AchievementProgress()
        let earned = Set(easy.record(solve(.sudoku, .beginner, hour: 3, minute: 14), at: date, context: context))
        XCTAssertTrue(earned.isSuperset(of: [AchievementID.nightOwl, .piInTheSky]))
    }

    func testHighDifficultySolvesCountNowThatEveryoneCanPlayThem() {
        var progress = AchievementProgress()
        let earned = Set(progress.record(solve(.sudoku, .expert, seconds: 20, typical: 300, hour: 3, minute: 14, hints: 1,
                                             mistakes: 0), at: date, context: context))
        XCTAssertEqual(earned, Set([.firstLight, .clockwork, .nightOwl, .piInTheSky, .houstonNoProblem, .gravityAssist]))
        XCTAssertEqual(progress.kindsSolvedCount, 1)
    }

    func testGravityAssistNeedsExactlyOneHint() {
        var progress = AchievementProgress()
        XCTAssertFalse(progress.record(solve(hints: 2), at: date, context: context).contains(.gravityAssist))
        XCTAssertTrue(progress.record(solve(.sudoku, .beginner, hints: 1), at: date, context: context).contains(.gravityAssist))
    }

    func testSpeedIsMeasuredAgainstThePuzzleNotAFlatNumber() {
        var progress = AchievementProgress()
        // Under a minute on a puzzle that usually takes 90 seconds: too small to count.
        XCTAssertFalse(progress.record(solve(seconds: 40, typical: 90), at: date, context: context).contains(.clockwork))
        // Lunar never counts for Clockwork, however big.
        XCTAssertFalse(progress.record(solve(.sudoku, .beginner, seconds: 40, typical: 300), at: date, context: context)
            .contains(.clockwork))
        // Expert is attainable for free now and obeys exactly the same relative threshold.
        var expert = AchievementProgress()
        XCTAssertTrue(expert.record(solve(.sudoku, .expert, seconds: 40, typical: 300), at: date, context: context)
            .contains(.clockwork))
        XCTAssertTrue(progress.record(solve(seconds: 59, typical: 120), at: date, context: context).contains(.clockwork))
    }

    func testNotRocketScienceIsEasyOnlyAndNotTrivial() {
        var progress = AchievementProgress()
        XCTAssertFalse(progress.record(solve(.sudoku, .beginner, seconds: 10, typical: 45), at: date, context: context)
            .contains(.notRocketScience))
        XCTAssertFalse(progress.record(solve(.sudoku, .medium, seconds: 10, typical: 200), at: date, context: context)
            .contains(.notRocketScience))
        XCTAssertTrue(progress.record(solve(.sudoku, .beginner, seconds: 29, typical: 60), at: date, context: context)
            .contains(.notRocketScience))
    }

    func testHoustonSkipsEasyAndNeedsNoMistakesOrChecks() {
        var progress = AchievementProgress()
        XCTAssertFalse(progress.record(solve(.sudoku, .beginner, mistakes: 0), at: date, context: context).contains(.houstonNoProblem))
        XCTAssertFalse(progress.record(solve(checks: 1, mistakes: 0), at: date, context: context).contains(.houstonNoProblem))
        XCTAssertTrue(progress.record(solve(.sudoku, .medium, mistakes: 0), at: date, context: context).contains(.houstonNoProblem))
    }

    func testEscapeVelocityNeedsThreeSkillSolvesInARow() {
        var progress = AchievementProgress()
        let quick = solve(seconds: 90, typical: 250)
        progress.record(quick, at: date, context: context)
        progress.record(quick, at: date, context: context)
        // A Lunar solve in between breaks the run.
        progress.record(solve(.sudoku, .beginner, seconds: 20), at: date, context: context)
        XCTAssertFalse(progress.record(quick, at: date, context: context).contains(.escapeVelocity))
        progress.record(quick, at: date, context: context)
        XCTAssertTrue(progress.record(quick, at: date, context: context).contains(.escapeVelocity))

        // Three tiny puzzles under five minutes don't count.
        var tiny = AchievementProgress()
        for _ in 0..<3 { tiny.record(solve(seconds: 30, typical: 60), at: date, context: context) }
        XCTAssertFalse(tiny.isEarned(.escapeVelocity))
    }

    func testDailyLevels() {
        var progress = AchievementProgress()
        XCTAssertEqual(progress.record(.dailyLevelCleared(level: 0, assisted: false), at: date), [.liftoff])
        // Unaided skips Lunar, needs no help, and never counts the Plus levels.
        XCTAssertEqual(progress.record(.dailyLevelCleared(level: 1, assisted: true), at: date), [])
        var highTier = AchievementProgress()
        XCTAssertTrue(highTier.record(.dailyLevelCleared(level: 3, assisted: false), at: date).contains(.unaided))
        XCTAssertEqual(progress.record(.dailyLevelCleared(level: 2, assisted: false), at: date), [.unaided])
    }

    func testStreaks() {
        var progress = AchievementProgress()
        let start = day(1, 1)
        // 30 days straight with no freeze.
        let straight = Dictionary(uniqueKeysWithValues: (0..<30).map { (start.offset(by: $0), start.offset(by: $0)) })
        let summary = Streak.summary(solves: straight, today: start.offset(by: 29))
        XCTAssertEqual(progress.record(.streak(summary), at: date), [.steadyOrbit])

        // A missed day covered by a freeze, then a solve: the freeze saved it.
        var saved = AchievementProgress()
        var solves = Dictionary(uniqueKeysWithValues: (0..<8).map { (start.offset(by: $0), start.offset(by: $0)) })
        solves[start.offset(by: 9)] = start.offset(by: 9)
        let frozen = Streak.summary(solves: solves, today: start.offset(by: 9))
        XCTAssertEqual(frozen.frozenDays, [start.offset(by: 8)])
        XCTAssertEqual(saved.record(.streak(frozen), at: date), [.reEntry])

        var year = AchievementProgress()
        var long = StreakSummary()
        long.current = 365
        long.best = 365
        long.stars = (0..<365).map { start.offset(by: $0) }
        XCTAssertEqual(year.record(.streak(long), at: date), [.steadyOrbit, .lightYear])

        // A run that has since broken still counts when an older save catches up.
        var broken = AchievementProgress()
        let history = Dictionary(uniqueKeysWithValues: (0..<30).map { (start.offset(by: $0), start.offset(by: $0)) })
        let later = Streak.summary(solves: history, today: start.offset(by: 60))
        XCTAssertEqual(later.current, 0)
        XCTAssertEqual(broken.catchUp(kindsSolved: [], firstLevelsSolved: [], streak: later, at: date, context: context),
                       [.steadyOrbit])
    }

    func testExpedition() {
        var progress = AchievementProgress()
        XCTAssertEqual(progress.record(.expeditionSitesExplored(count: Achievements.cartographerSites - 1), at: date), [])
        XCTAssertEqual(progress.record(.expeditionSitesExplored(count: Achievements.cartographerSites), at: date),
                       [.cartographer])

        let planets: Set<String> = ["a", "b"]
        progress.record(.expeditionLanding(systemID: "lumen", planet: "a", planetsInSystem: planets, day: day(2, 1)), at: date)
        // The next day starts the alignment over.
        XCTAssertEqual(progress.record(.expeditionLanding(systemID: "lumen", planet: "b", planetsInSystem: planets,
                                                          day: day(2, 2)), at: date), [])
        XCTAssertEqual(progress.record(.expeditionLanding(systemID: "lumen", planet: "a", planetsInSystem: planets,
                                                          day: day(2, 2)), at: date), [.planetaryAlignment])
    }

    /// Every achievement can be earned for free, so the free star system has to be enough for the
    /// Expedition ones.
    func testExpeditionAchievementsAreEarnableInTheFreeSystems() throws {
        let policy = AccessPolicy(rules: .bundled, entitlements: .none)
        let free = Expedition.systems.filter { policy.access(to: $0) == .free }
        let lumen = try XCTUnwrap(free.first)
        XCTAssertEqual(lumen.id, "lumen")
        var solved: [String: Set<Int>] = [:]
        for kind in lumen.kinds {
            // Planetary Alignment: each planet's first site is open from the start.
            let pack = try XCTUnwrap(Expedition.pack(for: kind))
            XCTAssertTrue(policy.access(toSite: pack.levels[0], started: false).isPlayable, "\(kind)")
            solved[pack.id] = Set(pack.levels.filter { policy.access(toSite: $0, started: false).isPlayable }.map(\.ref.index))
        }
        let explored = Expedition.freeLevelSitesSolved { solved[$0] ?? [] }
        XCTAssertEqual(explored, 25)
        XCTAssertGreaterThanOrEqual(explored, Achievements.cartographerSites)
        // Lumen alone already meets every achievement threshold. Additional eligible sites also count.
        for system in Expedition.systems where system.id != "lumen" {
            for kind in system.kinds { solved[Expedition.packID(for: kind)] = Set(0..<5) }
        }
        XCTAssertEqual(Expedition.freeLevelSitesSolved { solved[$0] ?? [] }, 115)
    }

    func testLeagues() {
        var progress = AchievementProgress()
        let monday = day(3, 1)
        XCTAssertEqual(progress.record(.leagueWeekSettled(week: monday, move: .demoted, tier: 0, topTier: 7, regainedPreviousLeague: true), at: date), [])
        // Two weeks later is not "the next week".
        var late = progress
        XCTAssertEqual(late.record(.leagueWeekSettled(week: monday.offset(by: 14), move: .promoted, tier: 1, topTier: 7, regainedPreviousLeague: true),
                                   at: date), [.promoted])
        XCTAssertEqual(progress.record(.leagueWeekSettled(week: monday.offset(by: 7), move: .promoted, tier: 1, topTier: 7, regainedPreviousLeague: true),
                                       at: date), [.promoted, .retrograde])
        XCTAssertEqual(progress.record(.leagueWeekSettled(week: monday.offset(by: 14), move: .promoted, tier: 7, topTier: 7, regainedPreviousLeague: true),
                                       at: date), [.eventHorizon])
    }

    func testRetrogradeNeedsSameLeagueAfterMigration() {
        var progress = AchievementProgress()
        let week = day(12, 21)
        _ = progress.record(.leagueWeekSettled(week: week, move: .demoted, tier: 3, topTier: 7,
                                                regainedPreviousLeague: false), at: date)
        XCTAssertEqual(progress.record(.leagueWeekSettled(week: week.offset(by: 7), move: .promoted,
            tier: 4, topTier: 9, regainedPreviousLeague: false), at: date), [.promoted])
        _ = progress.record(.leagueWeekSettled(week: week.offset(by: 14), move: .demoted,
            tier: 3, topTier: 9, regainedPreviousLeague: false), at: date)
        XCTAssertEqual(progress.record(.leagueWeekSettled(week: week.offset(by: 21), move: .promoted,
            tier: 4, topTier: 9, regainedPreviousLeague: true), at: date), [.retrograde])
    }

    func testSpacedOut() {
        var progress = AchievementProgress()
        XCTAssertEqual(progress.record(.opened(day: day(4, 1)), at: date), [])
        XCTAssertEqual(progress.record(.opened(day: day(4, 30)), at: date), [])
        XCTAssertEqual(progress.record(.opened(day: day(5, 29)), at: date), [])
        XCTAssertEqual(progress.record(.opened(day: day(6, 28)), at: date), [.spacedOut])
    }

    func testCatchUpCountsOlderSolvesQuietly() {
        var progress = AchievementProgress()
        let earned = progress.catchUp(kindsSolved: [.sudoku, .takuzu], firstLevelsSolved: ["alpha", "beta"],
                                      streak: nil, at: date, context: context)
        XCTAssertEqual(earned, [.firstLight, .polymath, .multiverse])
        XCTAssertEqual(progress.catchUp(kindsSolved: [], firstLevelsSolved: [], streak: nil, at: date, context: context), [])
    }

    func testSavesRoundTripAndOlderOrNewerSavesLoad() throws {
        var progress = AchievementProgress()
        progress.record(solve(level: PackLevelRef(packID: "alpha", index: 0)), at: date, context: context)
        progress.record(.opened(day: day(1, 1)), at: date)
        let data = try JSONEncoder().encode(progress)
        XCTAssertEqual(try JSONDecoder().decode(AchievementProgress.self, from: data), progress)
        XCTAssertEqual(try JSONDecoder().decode(AchievementProgress.self, from: Data("{}".utf8)), AchievementProgress())
        let newer = Data(#"{"earnedOn":{"someFutureBadge":0},"extra":true}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(AchievementProgress.self, from: newer).earnedCount, 0)
    }

    func testTypicalTimesGrowWithThePuzzle() {
        for kind in PuzzleKind.allCases {
            let easy = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 7)
            XCTAssertGreaterThan(Achievements.typicalSeconds(for: easy), 0, "\(kind)")
        }
        let small = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 3)
        let sudoku = PuzzleGenerator.generate(kind: .sudoku, difficulty: .hard, seed: 3)
        XCTAssertLessThan(Achievements.typicalSeconds(for: small), Achievements.typicalSeconds(for: sudoku))
        // A hard Sudoku is never a "quick" puzzle, so Clockwork on one means real speed.
        XCTAssertGreaterThanOrEqual(Achievements.typicalSeconds(for: sudoku), Achievements.clockworkTypical)
    }

    // MARK: Sessions

    func testCyclingACellOrFixingASlipIsNotAMistake() throws {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .medium, seed: 11)
        var session = GameSession(puzzle: puzzle)
        let open = (0..<puzzle.cellCount).filter { puzzle.givens[$0] == nil }
        let a = open[0], b = open[1]
        let wrongA = puzzle.solution[a] % 9 + 1
        session.set(a, to: wrongA)
        session.set(a, to: puzzle.solution[a]) // Fixed straight away.
        session.set(b, to: puzzle.solution[b])
        XCTAssertEqual(session.mistakesMade, 0)

        // Leaving a wrong value standing and moving on counts once.
        let c = open[2], d = open[3]
        session.set(c, to: puzzle.solution[c] % 9 + 1)
        session.set(d, to: puzzle.solution[d])
        XCTAssertEqual(session.mistakesMade, 1)
        XCTAssertEqual(session.checksUsed, 0)
        _ = session.clearMistakes()
        XCTAssertEqual(session.checksUsed, 1)
        XCTAssertEqual(session.mistakesMade, 1)
    }

    func testAWrongEntryLeftWhenCheckingCounts() {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .medium, seed: 12)
        var session = GameSession(puzzle: puzzle)
        let cell = (0..<puzzle.cellCount).first { puzzle.givens[$0] == nil }!
        session.set(cell, to: puzzle.solution[cell] % 9 + 1)
        XCTAssertEqual(session.clearMistakes(), 1)
        XCTAssertEqual(session.mistakesMade, 1)
    }

    func testAHintOpenedToItsRuleIsOneHint() {
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .medium, seed: 13)
        var session = GameSession(puzzle: puzzle)
        session.recordHint()
        session.recordHint(deepening: true)
        XCTAssertEqual(session.hintsUsed, 2)
        XCTAssertEqual(session.hintsOpened, 1)
        session.recordHint()
        XCTAssertEqual(session.hintsOpened, 2)
    }

    func testSolveReadsTheSession() throws {
        let puzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 5)
        var session = GameSession(puzzle: puzzle, packLevel: PackLevelRef(packID: "alpha", index: 0))
        for cell in 0..<puzzle.cellCount where puzzle.givens[cell] == nil { session.set(cell, to: puzzle.solution[cell]) }
        XCTAssertTrue(session.completed)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let at = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 3, minute: 14)))
        let solve = AchievementSolve(session: session, at: at, calendar: calendar)
        XCTAssertEqual(solve.hour, 3)
        XCTAssertEqual(solve.minute, 14)
        XCTAssertEqual(solve.mistakes, 0)
        XCTAssertEqual(solve.packLevel?.packID, "alpha")
    }
}
