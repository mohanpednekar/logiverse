import XCTest
@testable import PuzzleCore

final class GenerationTests: XCTestCase {
    /// Every kind × difficulty, across many seeds, must yield a validated puzzle.
    func testGeneratedPuzzlesAreUniquelySolvable() {
        for kind in PuzzleKind.allCases {
            for difficulty in Difficulty.allCases {
                for seed in UInt64(1)...12 {
                    let p = PuzzleGenerator.generateUnchecked(kind: kind, difficulty: difficulty, seed: seed)
                    let report = PuzzleValidator.validate(p)
                    XCTAssertTrue(report.isValid, "\(kind) \(difficulty) seed \(seed): \(report.issues)")
                }
            }
        }
    }

    func testGenerationIsDeterministic() {
        for kind in PuzzleKind.allCases {
            let a = PuzzleGenerator.generate(kind: kind, difficulty: .medium, seed: 42)
            let b = PuzzleGenerator.generate(kind: kind, difficulty: .medium, seed: 42)
            XCTAssertEqual(a, b, "\(kind)")
        }
    }

    func testDifficultyShapesPuzzles() {
        func givens(_ k: PuzzleKind, _ d: Difficulty) -> Int {
            PuzzleGenerator.generate(kind: k, difficulty: d, seed: 7).givens.compactMap { $0 }.count
        }
        XCTAssertGreaterThan(givens(.sudoku, .easy), givens(.sudoku, .hard))
        // Expert is a step beyond Hard: bigger boards, or the fewest clues with no easy start.
        XCTAssertLessThanOrEqual(givens(.sudoku, .expert), givens(.sudoku, .hard))
        for kind in [PuzzleKind.futoshiki, .takuzu, .nonogram, .latinSquare, .magicSquare, .maze, .queens] {
            XCTAssertGreaterThan(PuzzleGenerator.generate(kind: kind, difficulty: .expert, seed: 7).size,
                                 PuzzleGenerator.generate(kind: kind, difficulty: .hard, seed: 7).size, "\(kind)")
        }
        for seed in UInt64(0)...5 {
            let expert = PuzzleGenerator.generate(kind: .sudoku, difficulty: .expert, seed: seed)
            XCTAssertFalse(Sudoku.solvableWithSingles(expert.givens.map { $0 ?? 0 }), "\(seed)")
        }
        XCTAssertLessThan(PuzzleGenerator.generate(kind: .takuzu, difficulty: .easy, seed: 7).size,
                          PuzzleGenerator.generate(kind: .takuzu, difficulty: .hard, seed: 7).size)
    }

    func testEasyAndMediumPuzzlesNeedNoGuessing() {
        let seeds = Array(UInt64(0)...64) + [UInt64.max, UInt64.max - 1, 0x8000_0000_0000_0000]
        for difficulty in [Difficulty.easy, .medium] {
            for seed in seeds {
                let s = PuzzleGenerator.generateUnchecked(kind: .sudoku, difficulty: difficulty, seed: seed)
                XCTAssertTrue(Sudoku.solvableWithSingles(s.givens.map { $0 ?? 0 }), "Sudoku \(difficulty) \(seed)")
                let f = PuzzleGenerator.generateUnchecked(kind: .futoshiki, difficulty: difficulty, seed: seed)
                XCTAssertTrue(Futoshiki.solvableByLogic(n: f.size, grid: f.givens.map { $0 ?? 0 }, inequalities: f.inequalities), "Futoshiki \(difficulty) \(seed)")
                let t = PuzzleGenerator.generateUnchecked(kind: .takuzu, difficulty: difficulty, seed: seed)
                XCTAssertTrue(Takuzu.solvableByLogic(t.givens.map { $0 ?? -1 }, n: t.size), "Takuzu \(difficulty) \(seed)")
                let g = PuzzleGenerator.generateUnchecked(kind: .nonogram, difficulty: difficulty, seed: seed)
                XCTAssertTrue(Nonogram.solvableByLineLogic(n: g.size, rows: g.rowClues, cols: g.columnClues), "Nonogram \(difficulty) \(seed)")
                for puzzle in [s, f, t, g] {
                    XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
                    XCTAssertEqual(puzzle.seed, seed)
                    XCTAssertEqual(puzzle, PuzzleGenerator.generateUnchecked(kind: puzzle.kind, difficulty: difficulty, seed: seed))
                }
            }
        }
    }

    func testNonogramFallbackIsBoundedDeterministicAndSolvable() {
        // Force the fallback rather than hoping rare slow random seeds hit it.
        for difficulty in Difficulty.allCases {
            for seed in [UInt64(0), 1, 42, UInt64.max] {
                let g = Nonogram.generate(difficulty: difficulty, seed: seed, attemptLimit: 0)
                XCTAssertEqual(g, Nonogram.generate(difficulty: difficulty, seed: seed, attemptLimit: 0))
                XCTAssertEqual(g.seed, seed)
                XCTAssertEqual(g.size, Nonogram.size(for: difficulty))
                XCTAssertTrue(Nonogram.solvableByLineLogic(n: g.size, rows: g.rowClues, cols: g.columnClues))
                XCTAssertTrue(PuzzleValidator.validate(g).isValid)
                let filled = g.solution.reduce(0, +)
                XCTAssertGreaterThan(filled, g.cellCount / 4)
                XCTAssertLessThan(filled, g.cellCount * 4 / 5)
            }
        }
    }
}

final class ValidatorTests: XCTestCase {
    func testRejectsAmbiguousSudoku() {
        let p = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 3)
        let empty = Puzzle(kind: .sudoku, difficulty: .easy, seed: 0, size: 9,
                           givens: Array(repeating: nil, count: 81), solution: p.solution)
        XCTAssertTrue(PuzzleValidator.validate(empty).issues.contains(.multipleSolutions))
    }

    func testUniqueHardSudokuCannotBeLabelledEasyOrMedium() {
        let given = "100007090030020008009600500005300900010080002600004000300000010040000007007000300"
            .compactMap { $0.wholeNumberValue }
        let solution = "162857493534129678789643521475312986913586742628794135356478219241935867897261354"
            .compactMap { $0.wholeNumberValue }
        XCTAssertEqual(Sudoku.countSolutions(given), 1)
        XCTAssertFalse(Sudoku.solvableWithSingles(given))
        for difficulty in [Difficulty.easy, .medium, .hard] {
            let p = Puzzle(kind: .sudoku, difficulty: difficulty, seed: 0, size: 9,
                           givens: given.map { $0 == 0 ? nil : $0 }, solution: solution)
            let report = PuzzleValidator.validate(p)
            if difficulty == .hard {
                XCTAssertTrue(report.isValid)
            } else {
                XCTAssertEqual(report.issues, [.requiresGuessing])
            }
        }
    }

    func testRejectsWrongSolution() {
        let p = PuzzleGenerator.generate(kind: .futoshiki, difficulty: .easy, seed: 3)
        var bad = p.solution
        bad.swapAt(0, 1)
        let broken = Puzzle(kind: .futoshiki, difficulty: .easy, seed: 0, size: p.size,
                            givens: p.givens, solution: bad, inequalities: p.inequalities)
        XCTAssertFalse(PuzzleValidator.validate(broken).isValid)
    }

    func testNonogramLineSolver() {
        XCTAssertEqual(Nonogram.solveLine([3], [-1, -1, -1, -1]), [-1, 1, 1, -1])
        XCTAssertEqual(Nonogram.solveLine([1, 1], [-1, -1, -1]), [1, 0, 1])
        XCTAssertEqual(Nonogram.solveLine([], [-1, -1]), [0, 0])
        XCTAssertNil(Nonogram.solveLine([2], [1, 0, 1]))
    }

    func testTakuzuRules() {
        XCTAssertTrue(Takuzu.isValidSolution(n: 4, [0, 1, 1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 1, 1, 0, 0]))
        XCTAssertFalse(Takuzu.isValidSolution(n: 4, [0, 1, 1, 0, 0, 1, 1, 0, 1, 0, 0, 1, 1, 0, 0, 1]))
    }
}

final class SessionTests: XCTestCase {
    func testSolvingCompletesAndUndoWorks() {
        let p = PuzzleGenerator.generate(kind: .sudoku, difficulty: .easy, seed: 11)
        var s = GameSession(puzzle: p)
        let open = (0..<81).filter { p.givens[$0] == nil }
        s.set(open[0], to: p.solution[open[0]] % 9 + 1)
        XCTAssertNotNil(s.undo())
        XCTAssertNil(s.entries[open[0]])
        for c in open { s.set(c, to: p.solution[c]) }
        XCTAssertTrue(s.completed)
        XCTAssertFalse(s.set(open[0], to: nil))
    }

    func testNotesClearWhenPeerIsPlaced() {
        let p = PuzzleGenerator.generate(kind: .sudoku, difficulty: .medium, seed: 5)
        var s = GameSession(puzzle: p)
        let open = (0..<81).filter { p.givens[$0] == nil }
        let a = open[0]
        let peer = open.first { $0 != a && $0 / 9 == a / 9 }!
        s.toggleNote(p.solution[a], at: peer)
        s.set(a, to: p.solution[a])
        XCTAssertFalse(s.notes[peer].contains(p.solution[a]))
        XCTAssertEqual(s.undo(), a)
        XCTAssertNil(s.entries[a])
        XCTAssertTrue(s.notes[peer].contains(p.solution[a]))
    }

    func testHintAndNonogramCompletion() {
        let p = PuzzleGenerator.generate(kind: .nonogram, difficulty: .easy, seed: 2)
        var s = GameSession(puzzle: p)
        for c in 0..<p.cellCount where p.solution[c] == 1 { s.set(c, to: 1) }
        XCTAssertTrue(s.completed, "blank cells count as empty")
        var t = GameSession(puzzle: p)
        XCTAssertNotNil(t.nextHint)
        t.recordHint()
        XCTAssertEqual(t.hintsUsed, 1)
        XCTAssertEqual(t.entries, p.startEntries, "a hint never fills anything in")
    }

    func testUndoRestoresNoteCleanupAcrossRowColumnAndBox() {
        let puzzle = Puzzle(kind: .sudoku, difficulty: .easy, seed: 1, size: 9,
                            givens: Array(repeating: nil, count: 81),
                            solution: (0..<81).map { ($0 / 9 * 3 + $0 / 27 + $0 % 9) % 9 + 1 })
        var s = GameSession(puzzle: puzzle)
        for cell in [1, 9, 10, 40] {
            s.toggleNote(1, at: cell)
            s.toggleNote(2, at: cell)
        }
        s.toggleNote(1, at: 0)
        s.set(0, to: 1)
        XCTAssertEqual(s.notes[1], [2])
        XCTAssertEqual(s.notes[9], [2])
        XCTAssertEqual(s.notes[10], [2])
        XCTAssertEqual(s.notes[40], [1, 2])
        XCTAssertEqual(s.undo(), 0)
        XCTAssertEqual(s.notes[0], [1])
        for cell in [1, 9, 10, 40] { XCTAssertEqual(s.notes[cell], [1, 2]) }
        // The previous action, not a peer cleanup submove, is next.
        XCTAssertEqual(s.undo(), 0)
        XCTAssertTrue(s.notes[0].isEmpty)
    }

    func testDailyDayRoundTripAndLegacySessionDecoding() throws {
        let day = DayKey(year: 2026, month: 12, day: 21)
        var s = GameSession(puzzle: DailyChallenge.puzzle(for: .sudoku, day: day), dailyDay: day)
        let cell = (0..<s.puzzle.cellCount).first { !s.isGiven($0) }!
        s.toggleNote(1, at: cell)
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        XCTAssertEqual(try decoder.decode(GameSession.self, from: encoder.encode(s)), s)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(s)) as? [String: Any])
        legacy.removeValue(forKey: "dailyDay")
        var restored = try decoder.decode(GameSession.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(restored.dailyDay)
        XCTAssertEqual(restored.notes[cell], [1])
        restored.identifyDaily(day)
        XCTAssertEqual(restored, s)
    }

    func testSessionRoundTripsThroughCodable() throws {
        var s = GameSession(puzzle: PuzzleGenerator.generate(kind: .futoshiki, difficulty: .medium, seed: 9))
        let cell = (0..<s.puzzle.cellCount).first { s.puzzle.givens[$0] == nil }!
        s.toggleNote(2, at: cell)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(GameSession.self, from: data), s)
    }
}

final class DailyTests: XCTestCase {
    func testWeekdayAndDifficultyRamp() {
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 21).isoWeekday, 1)  // Monday
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 20).isoWeekday, 7)  // Sunday
        XCTAssertEqual(DayKey(year: 2000, month: 2, day: 29).isoWeekday, 2)   // Tuesday
        XCTAssertEqual(DailyChallenge.difficulty(for: DayKey(year: 2026, month: 12, day: 21)), .easy)
        XCTAssertEqual(DailyChallenge.difficulty(for: DayKey(year: 2026, month: 12, day: 26)), .hard)
    }

    func testDailyPuzzleIsStableAndDistinctPerDay() {
        let d = DayKey(year: 2026, month: 12, day: 23)
        XCTAssertEqual(DailyChallenge.puzzle(for: .takuzu, day: d), DailyChallenge.puzzle(for: .takuzu, day: d))
        XCTAssertNotEqual(DailyChallenge.seed(for: .takuzu, day: d), DailyChallenge.seed(for: .takuzu, day: d.adding(days: 1)))
    }

    func testGregorianDayKeyUsesLocalBoundaryNotDeviceCalendar() throws {
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = utc
        let date = try XCTUnwrap(gregorian.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 2)))
        let expected = DayKey(year: 2026, month: 12, day: 21)
        XCTAssertEqual(DayKey(date: date, calendar: buddhist), expected)
        XCTAssertEqual(expected.date(calendar: buddhist), expected.date(calendar: gregorian))
        XCTAssertEqual(expected.adding(days: 1, calendar: buddhist), DayKey(year: 2026, month: 12, day: 22))
        // UTC is already Monday; UTC-5 is still Sunday. Calendar choice does not modify either seed.
        buddhist.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -5 * 3600))
        XCTAssertEqual(DayKey(date: date, calendar: buddhist), DayKey(year: 2026, month: 12, day: 20))
        XCTAssertEqual(expected.isoWeekday, 1)
    }

    /// Golden values pin the RNG so the Android port can verify it matches.
    func testSeededRandomGoldenValues() {
        var r = SeededRandom(seed: 0)
        XCTAssertEqual(r.next(), 0xE220_A839_7B1D_CDAF)
        XCTAssertEqual(r.next(), 0x6E78_9E6A_A1B9_65F4)
    }
}

final class BatchTests: XCTestCase {
    func testBatchUndoesAsOneStep() {
        let p = PuzzleGenerator.generate(kind: .nonogram, difficulty: .medium, seed: 4)
        var s = GameSession(puzzle: p)
        s.set(0, to: 0)
        s.beginBatch()
        s.set(1, to: 1); s.set(2, to: 1); s.set(3, to: 1)
        s.endBatch()
        s.undo()
        XCTAssertEqual(Array(s.entries[0...3]), [0, nil, nil, nil])
        s.undo()
        XCTAssertNil(s.entries[0])
    }
}
