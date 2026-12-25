import XCTest
@testable import PuzzleCore

/// Engines for the puzzle types added with the world packs.
final class MagicSquareTests: XCTestCase {
    /// The Lo Shu square.
    private let loShu = [4, 9, 2, 3, 5, 7, 8, 1, 6]
    /// Dürer's square from Melencolia I (1514).
    private let durer = [16, 3, 2, 13, 5, 10, 11, 8, 9, 6, 7, 12, 4, 15, 14, 1]

    func testConstants() {
        XCTAssertEqual(MagicSquare.constant(3), 15)
        XCTAssertEqual(MagicSquare.constant(4), 34)
    }

    func testRecognisesHistoricSquares() {
        XCTAssertTrue(MagicSquare.isValidSolution(n: 3, loShu))
        XCTAssertTrue(MagicSquare.isValidSolution(n: 4, durer))
        XCTAssertFalse(MagicSquare.isValidSolution(n: 3, [1, 2, 3, 4, 5, 6, 7, 8, 9]))
        // Rows and columns fine but a diagonal off: swap two columns of Lo Shu.
        XCTAssertFalse(MagicSquare.isValidSolution(n: 3, [9, 4, 2, 5, 3, 7, 1, 8, 6]))
        XCTAssertFalse(MagicSquare.isValidSolution(n: 3, [5, 5, 5, 5, 5, 5, 5, 5, 5]))
    }

    func testCountsEveryOrderThreeSquare() {
        // Eight 3×3 magic squares: the Lo Shu and its rotations and reflections.
        XCTAssertEqual(MagicSquare.countSolutions(n: 3, grid: Array(repeating: 0, count: 9), limit: 100), 8)
        XCTAssertEqual(MagicSquare.countSolutions(n: 3, grid: [4, 0, 0, 0, 0, 0, 0, 0, 0], limit: 100), 2)
        XCTAssertEqual(MagicSquare.countSolutions(n: 3, grid: [4, 9, 0, 0, 0, 0, 0, 0, 0], limit: 100), 1)
        XCTAssertEqual(MagicSquare.countSolutions(n: 3, grid: [5, 0, 0, 0, 0, 0, 0, 0, 0], limit: 100), 0)
        XCTAssertEqual(MagicSquare.countSolutions(n: 3, grid: [4, 4, 0, 0, 0, 0, 0, 0, 0]), 0)
    }

    func testLogicSolverNeedsEnoughClues() {
        XCTAssertTrue(MagicSquare.solvableByLogic(n: 3, grid: [4, 9, 0, 0, 0, 0, 0, 0, 0]))
        XCTAssertFalse(MagicSquare.solvableByLogic(n: 3, grid: Array(repeating: 0, count: 9)))
        var nearlyDurer = durer
        for i in [0, 5, 10, 15, 3, 6] { nearlyDurer[i] = 0 }
        XCTAssertTrue(MagicSquare.solvableByLogic(n: 4, grid: nearlyDurer))
    }

    func testConflictsShowRuleBreaksOnly() {
        // A repeated number.
        var entries: [Int?] = Array(repeating: nil, count: 9)
        entries[0] = 4; entries[8] = 4
        XCTAssertEqual(MagicSquare.conflicts(n: 3, entries), [0, 8])
        // A full row with the wrong total.
        entries = [1, 2, 3, nil, nil, nil, nil, nil, nil]
        XCTAssertEqual(MagicSquare.conflicts(n: 3, entries), [0, 1, 2])
        // A partial line already over the total marks only its filled cells.
        entries = [9, 8, nil, nil, nil, nil, nil, nil, nil]
        XCTAssertEqual(MagicSquare.conflicts(n: 3, entries), [0, 1])
        // Right so far: no conflicts.
        entries = [4, 9, 2, nil, 5, nil, nil, nil, nil]
        XCTAssertEqual(MagicSquare.conflicts(n: 3, entries), [])
    }

    func testGeneratedSquaresAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...15 {
                let p = MagicSquare.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, MagicSquare.size(for: difficulty))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertEqual(p.symbols, Array(1...(p.size * p.size)))
                XCTAssertEqual(p.magicConstant, MagicSquare.constant(p.size))
                XCTAssertLessThan(p.givens.compactMap { $0 }.count, p.cellCount)
            }
        }
    }

    func testBuiltFiveByFiveSquaresAreMagic() {
        for seed in UInt64(0)...40 {
            var rng = SeededRandom(seed: seed)
            let square = MagicSquare.constructedSolution(n: 5, rng: &rng)
            XCTAssertTrue(MagicSquare.isValidSolution(n: 5, square), "\(seed)")
        }
        XCTAssertEqual(MagicSquare.constant(5), 65)
    }

    func testFiveByFiveSquaresAreProvedUniqueByLogic() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...8 {
                let p = PuzzleGenerator.generate(kind: .magicSquare, difficulty: difficulty, seed: seed, size: 5)
                XCTAssertEqual(p.size, 5)
                XCTAssertEqual(p.symbols.count, 25)
                XCTAssertEqual(p.magicConstant, 65)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertTrue(MagicSquare.solvableByLogic(n: 5, grid: p.givens.map { $0 ?? 0 }))
                XCTAssertLessThan(p.givens.compactMap { $0 }.count, 25)
            }
        }
        let easy = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .easy, seed: 1, size: 5)
        let hard = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .hard, seed: 1, size: 5)
        XCTAssertGreaterThan(easy.givens.compactMap { $0 }.count, hard.givens.compactMap { $0 }.count)

        // A 5×5 puzzle that needs guessing is rejected, not searched.
        var sparse = Array<Int?>(repeating: nil, count: 25)
        sparse[0] = easy.solution[0]
        let guessy = Puzzle(kind: .magicSquare, difficulty: .hard, seed: 0, size: 5, givens: sparse, solution: easy.solution)
        XCTAssertEqual(PuzzleValidator.validate(guessy).issues, [.requiresGuessing])
    }

    func testDiagonalsCountAsRuleGroups() {
        let p = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .easy, seed: 3)
        XCTAssertEqual(Rules.groups(of: p).count, 8)
        XCTAssertEqual(Rules.completedGroups(in: p, entries: p.solution.map { Optional($0) }).count, 8)
    }

    func testPlacingANumberClearsItsNoteEverywhere() {
        let p = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .medium, seed: 5)
        var s = GameSession(puzzle: p)
        let open = (0..<p.cellCount).filter { p.givens[$0] == nil }
        XCTAssertGreaterThan(open.count, 2)
        let value = p.solution[open[0]]
        s.toggleNote(value, at: open[1])
        s.toggleNote(value, at: open[2])
        s.set(open[0], to: value)
        XCTAssertFalse(s.notes[open[1]].contains(value))
        XCTAssertFalse(s.notes[open[2]].contains(value))
        s.undo()
        XCTAssertTrue(s.notes[open[1]].contains(value))
    }
}

final class LatinSquareTests: XCTestCase {
    func testGeneratedSquaresAreLogicallySolvable() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...15 {
                let p = LatinSquare.generate(difficulty: difficulty, seed: seed)
                XCTAssertEqual(p.size, LatinSquare.size(for: difficulty))
                XCTAssertTrue(p.inequalities.isEmpty)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed)")
                XCTAssertTrue(Futoshiki.solvableByLogic(n: p.size, grid: p.givens.map { $0 ?? 0 }, inequalities: []))
            }
        }
    }

    func testHarderSquaresAreBiggerAndSparser() {
        let easy = LatinSquare.generate(difficulty: .easy, seed: 9)
        let hard = LatinSquare.generate(difficulty: .hard, seed: 9)
        func density(_ p: Puzzle) -> Double { Double(p.givens.compactMap { $0 }.count) / Double(p.cellCount) }
        XCTAssertLessThan(easy.size, hard.size)
        XCTAssertGreaterThan(density(easy), density(hard))
    }

    func testRulesAndConflicts() {
        XCTAssertTrue(Futoshiki.isValidSolution(n: 3, [1, 2, 3, 2, 3, 1, 3, 1, 2], inequalities: []))
        XCTAssertFalse(Futoshiki.isValidSolution(n: 3, [1, 2, 3, 1, 2, 3, 3, 1, 2], inequalities: []))
        let p = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 1)
        var entries = p.givens
        let open = (0..<p.size).filter { entries[$0] == nil }
        let used = (0..<p.size).compactMap { entries[$0] }
        if let cell = open.first, let clash = used.first {
            entries[cell] = clash
            XCTAssertTrue(Rules.conflicts(in: p, entries: entries).contains(cell))
        }
    }
}

final class PackTests: XCTestCase {
    private var catalog: PackCatalog { .bundled }

    func testBundledCatalogLoads() {
        XCTAssertGreaterThanOrEqual(catalog.packs.count, 10)
        XCTAssertFalse(catalog.regions.isEmpty)
        XCTAssertEqual(Set(catalog.packs.map(\.id)).count, catalog.packs.count)
        for pack in catalog.packs {
            XCTAssertNotNil(catalog.regions.first { $0.id == pack.regionID }, pack.id)
            XCTAssertFalse(pack.blurb.isEmpty, pack.id)
            XCTAssertFalse(pack.origin.isEmpty, pack.id)
            XCTAssertEqual(pack.levels.map(\.ref.index), Array(pack.levels.indices), pack.id)
        }
    }

    func testEveryPuzzleTypeHasAPack() {
        let covered = Set(catalog.packs.flatMap(\.kinds))
        XCTAssertEqual(covered, Set(PuzzleKind.releasedKindsV1))
    }

    /// Every level of every shipped pack generates a validated, deterministic puzzle, and
    /// difficulty never drops within a pack's curve for a given puzzle type.
    func testEveryLevelOfEveryPackIsValid() {
        var seeds = Set<UInt64>()
        for pack in catalog.packs {
            var hardestSoFar: [PuzzleKind: Difficulty] = [:]
            for level in pack.levels {
                let p = PuzzleGenerator.generateUnchecked(kind: level.kind, difficulty: level.difficulty,
                                                          seed: level.seed, size: level.size)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(level.id)")
                if let size = level.size { XCTAssertEqual(p.size, size, level.id) }
                XCTAssertEqual(level.puzzle(), p, "\(level.id) must not need a fallback seed")
                if let previous = hardestSoFar[level.kind] { XCTAssertGreaterThanOrEqual(level.difficulty, previous, level.id) }
                hardestSoFar[level.kind] = level.difficulty
                XCTAssertTrue(seeds.insert(level.seed).inserted, "\(level.id) repeats a seed")
            }
        }
    }

    func testLevelSeedsAreStable() {
        // Pack levels must never change once shipped; pin the derivation.
        XCTAssertEqual(Seeds.code(for: "lo-shu"), Seeds.code(for: "lo-shu"))
        let level = catalog.pack(id: "lo-shu")?.level(0)
        XCTAssertEqual(level?.seed, Seeds.combine(Seeds.code(for: "lo-shu"), 0))
        XCTAssertEqual(level?.kind, .magicSquare)
        XCTAssertEqual(level?.difficulty, .easy)
        XCTAssertNil(catalog.pack(id: "lo-shu")?.level(12))
        XCTAssertEqual(catalog.level(PackLevelRef(packID: "lo-shu", index: 3))?.number, 4)
    }

    func testDecodingRulesAndForwardCompatibility() throws {
        func json(_ packs: String, version: Int = 1) -> Data {
            Data(#"{"version": \#(version), "regions": [{"id": "r", "name": "R"}], "packs": [\#(packs)]}"#.utf8)
        }
        let pack = #"{"id": "p", "name": "P", "region": "r", "origin": "O", "blurb": "B", "kind": "sudoku", "curve": [{"difficulty": "easy", "count": 2}, {"kind": "takuzu", "difficulty": "hard", "count": 1}]}"#
        let decoded = try PackCatalog.decode(json(pack))
        XCTAssertEqual(decoded.packs.first?.levels.map(\.kind), [.sudoku, .sudoku, .takuzu])
        XCTAssertEqual(decoded.packs.first?.kinds, [.sudoku, .takuzu])

        // A puzzle type from a newer app is skipped, not fatal, and its empty region hides.
        let future = #"{"id": "f", "name": "F", "region": "r", "origin": "O", "blurb": "B", "kind": "tangram", "curve": [{"difficulty": "easy", "count": 2}]}"#
        let skipped = try PackCatalog.decode(json(future))
        XCTAssertTrue(skipped.packs.isEmpty)
        XCTAssertTrue(skipped.regions.isEmpty)

        let pinned = #"{"id": "s", "name": "S", "region": "r", "origin": "O", "blurb": "B", "kind": "sudoku", "seeds": [7, 8], "curve": [{"difficulty": "easy", "count": 2}]}"#
        XCTAssertEqual(try PackCatalog.decode(json(pinned)).packs.first?.levels.map(\.seed), [7, 8])

        XCTAssertThrowsError(try PackCatalog.decode(json(pack + "," + pack)))
        XCTAssertThrowsError(try PackCatalog.decode(json(pack, version: 2)))
        XCTAssertThrowsError(try PackCatalog.decode(json(pack.replacingOccurrences(of: #""region": "r""#, with: #""region": "x""#))))
        XCTAssertThrowsError(try PackCatalog.decode(json(pinned.replacingOccurrences(of: "[7, 8]", with: "[7]"))))

        // A size override only where the type supports it.
        let five = #"{"id": "m", "name": "M", "region": "r", "origin": "O", "blurb": "B", "kind": "magicSquare", "curve": [{"difficulty": "medium", "count": 1, "size": 5}]}"#
        XCTAssertEqual(try PackCatalog.decode(json(five)).packs.first?.levels.first?.size, 5)
        XCTAssertNil(decoded.packs.first?.levels.first?.size)
        XCTAssertThrowsError(try PackCatalog.decode(json(five.replacingOccurrences(of: "magicSquare", with: "sudoku"))))
    }

    func testSessionsRememberTheirPackLevelAndOldSavesStillLoad() throws {
        let ref = PackLevelRef(packID: "lo-shu", index: 2)
        let level = try XCTUnwrap(catalog.level(ref))
        let session = GameSession(puzzle: level.puzzle(), packLevel: ref)
        let decoded = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(decoded.packLevel, ref)

        // A save written before packs existed has no packLevel key.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(GameSession(puzzle: level.puzzle()))) as? [String: Any])
        json.removeValue(forKey: "packLevel")
        let legacy = try JSONDecoder().decode(GameSession.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.packLevel)
    }
    func testEndlessCollectionsPinCuratedAndFreshSeeds() throws {
        var seeds = Set(catalog.packs.flatMap { $0.levels.map(\.seed) })
        for base in catalog.packs {
            XCTAssertEqual(catalog.collection(baseID: base.id, cycle: 0), base)
            for cycle in 1...10 {
                let pack = try XCTUnwrap(catalog.collection(baseID: base.id, cycle: cycle))
                XCTAssertEqual(WorldCollectionID.parse(pack.id)?.baseID, base.id)
                XCTAssertEqual(WorldCollectionID.parse(pack.id)?.cycle, cycle)
                XCTAssertEqual(catalog.pack(id: pack.id), pack)
                XCTAssertEqual(pack.stages, base.stages)
                XCTAssertEqual(pack.regionID, base.regionID)
                for level in pack.levels {
                    XCTAssertTrue(seeds.insert(level.seed).inserted, level.id)
                    XCTAssertEqual(catalog.level(level.ref), level)
                }
                for level in cycle == 1 ? pack.levels : Array(pack.levels.prefix(1)) {
                    let puzzle = level.puzzle()
                    XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid, level.id)
                    XCTAssertEqual(level.puzzle(), puzzle, level.id)
                }
            }
        }
        XCTAssertEqual(catalog.collection(baseID: "lo-shu", cycle: 1)?.levels.first?.seed, 16091219660759964818)
        for id in ["world-v1/lo-shu/0", "world-v1/lo-shu/01", "world-v1/lo-shu/-1", "world-v1/ghost/1", "world-v2/lo-shu/1", "world-v1/lo-shu/1/extra"] {
            XCTAssertNil(catalog.pack(id: id), id)
        }
    }

    func testLegacyLedgerAdvancesOnlyWhenEntireCollectionIsSolved() throws {
        let base = try XCTUnwrap(catalog.pack(id: "lo-shu"))
        let generated = try XCTUnwrap(catalog.collection(baseID: base.id, cycle: 1))
        var solved = [base.id: Set(base.levels.dropLast().map(\.ref.index))]
        func active() -> PuzzlePack? { catalog.activeCollection(baseID: base.id, solved: { solved[$0] ?? [] }) }
        XCTAssertEqual(active(), base)
        solved[base.id]?.insert(base.levels.count - 1)
        XCTAssertEqual(active(), generated)
        solved[generated.id] = [0]
        XCTAssertEqual(active(), generated)
        XCTAssertEqual(catalog.level(base.levels[0].ref), base.levels[0])
        let session = GameSession(puzzle: generated.levels[0].puzzle(), packLevel: generated.levels[0].ref)
        let reread = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(reread.packLevel, session.packLevel)
        XCTAssertEqual(reread.puzzle, session.puzzle)
        solved[generated.id] = Set(generated.levels.map(\.ref.index))
        XCTAssertEqual(WorldCollectionID.parse(try XCTUnwrap(active()).id)?.cycle, 2)
        XCTAssertEqual(catalog.level(generated.levels[0].ref), generated.levels[0])
    }
}
