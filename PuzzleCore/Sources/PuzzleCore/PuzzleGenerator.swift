import Foundation

public enum PuzzleGenerator {
    /// Deterministically generates a puzzle. The result has already passed
    /// `PuzzleValidator`: a puzzle that fails validation is never returned.
    ///
    /// `size` overrides the difficulty's usual grid size where the type allows it
    /// (see `supportedSizes(_:)`); packs use it for 5×5 magic squares.
    /// The generator version new puzzles are built with. Puzzles that players can come back to
    /// (dailies, pack levels) must never change once shipped: see `DailyChallenge.generatorHistory`.
    public static let currentVersion = 1

    public static func generate(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64, size: Int? = nil,
                                version: Int = currentVersion) -> Puzzle {
        // Only version 1 exists so far. A later version keeps this path for older puzzles.
        precondition(version == 1, "unknown generator version \(version)")
        var attemptSeed = seed
        while true {
            let puzzle = generateUnchecked(kind: kind, difficulty: difficulty, seed: attemptSeed, size: size)
            if PuzzleValidator.validate(puzzle).isValid {
                return puzzle
            }
            // Should never happen; derive a new seed rather than ship a broken puzzle.
            attemptSeed = Seeds.combine(attemptSeed, 0xBAD)
        }
    }

    /// A fresh random puzzle (seed drawn from the system RNG).
    public static func random(kind: PuzzleKind, difficulty: Difficulty) -> Puzzle {
        generate(kind: kind, difficulty: difficulty, seed: UInt64.random(in: 1...UInt64.max))
    }

    /// Grid sizes a pack may ask for with a size override. Empty means the type has none.
    public static func supportedSizes(_ kind: PuzzleKind) -> Set<Int> {
        switch kind {
        case .magicSquare: [3, 4, 5]
        default: []
        }
    }

    /// Number grids whose Beginner puzzle is the Easy one with squares filled in. The rest
    /// get their own smaller boards or spare moves in their generators.
    static let beginnerFillsKinds: Set<PuzzleKind> = [
        .sudoku, .futoshiki, .takuzu, .latinSquare, .magicSquare, .knightsTour, .skyscrapers,
        .kropki, .jigsawSudoku, .sumCages, .cageMath,
    ]

    /// The Easy puzzle from the same seed with a third of its empty squares (at least one)
    /// filled in from the solution. More numbers never take away an answer or a deduction, so
    /// it stays unique and solvable by the same logic.
    static func beginner(from easy: Puzzle) -> Puzzle {
        var rng = SeededRandom(seed: Seeds.combine(easy.seed, Seeds.code(for: "beginner")))
        let empty = easy.givens.indices.filter { easy.givens[$0] == nil }
        var givens = easy.givens
        for i in rng.shuffled(empty).prefix((empty.count + 2) / 3) { givens[i] = easy.solution[i] }
        return Puzzle(kind: easy.kind, difficulty: .beginner, seed: easy.seed, size: easy.size,
                      givens: givens, solution: easy.solution, inequalities: easy.inequalities,
                      rowClues: easy.rowClues, columnClues: easy.columnClues, layout: easy.layout,
                      cages: easy.cages)
    }

    static func generateUnchecked(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64, size: Int? = nil) -> Puzzle {
        if difficulty == .beginner && beginnerFillsKinds.contains(kind) {
            return beginner(from: generateUnchecked(kind: kind, difficulty: .easy, seed: seed, size: size))
        }
        if let size, supportedSizes(kind).contains(size) {
            switch kind {
            case .magicSquare: return MagicSquare.generate(difficulty: difficulty, seed: seed, size: size)
            default: break
            }
        }
        switch kind {
        case .sudoku: return Sudoku.generate(difficulty: difficulty, seed: seed)
        case .futoshiki: return Futoshiki.generate(difficulty: difficulty, seed: seed)
        case .takuzu: return Takuzu.generate(difficulty: difficulty, seed: seed)
        case .nonogram: return Nonogram.generate(difficulty: difficulty, seed: seed)
        case .latinSquare: return LatinSquare.generate(difficulty: difficulty, seed: seed)
        case .magicSquare: return MagicSquare.generate(difficulty: difficulty, seed: seed)
        case .maze: return Maze.generate(difficulty: difficulty, seed: seed)
        case .pegSolitaire: return PegSolitaire.generate(difficulty: difficulty, seed: seed)
        case .shapeFit: return ShapeFit.generate(difficulty: difficulty, seed: seed)
        case .sowing: return Sowing.generate(difficulty: difficulty, seed: seed)
        case .queens: return Queens.generate(difficulty: difficulty, seed: seed)
        case .mapColouring: return MapColouring.generate(difficulty: difficulty, seed: seed)
        case .knightsTour: return KnightsTour.generate(difficulty: difficulty, seed: seed)
        case .storehouseSowing: return StorehouseSowing.generate(difficulty: difficulty, seed: seed)
        case .towerOfHanoi: return TowerOfHanoi.generate(difficulty: difficulty, seed: seed)
        case .waterJugs: return WaterJugs.generate(difficulty: difficulty, seed: seed)
        case .skyscrapers: return Skyscrapers.generate(difficulty: difficulty, seed: seed)
        case .kropki: return Kropki.generate(difficulty: difficulty, seed: seed)
        case .jigsawSudoku: return JigsawSudoku.generate(difficulty: difficulty, seed: seed)
        case .sumCages: return SumCages.generate(difficulty: difficulty, seed: seed)
        case .cageMath: return CageMath.generate(difficulty: difficulty, seed: seed)
        case .lightUp: return LightUp.generate(difficulty: difficulty, seed: seed)
        case .loneNumbers: return LoneNumbers.generate(difficulty: difficulty, seed: seed)
        case .slidingTiles: return SlidingTiles.generate(difficulty: difficulty, seed: seed)
        }
    }
}

public enum PuzzleValidator {
    /// Sliding tile saves must be valid permutations reachable from the ordered goal.
    public static func isReachableSlidingTilesPosition(_ entries: [Int?]) -> Bool {
        SlidingTiles.distance(entries) != nil
    }

    public enum Issue: Equatable, Sendable {
        case malformed(String)
        case solutionBreaksRules
        case givensContradictSolution
        case noSolution
        case multipleSolutions
        case requiresGuessing
    }

    public struct Report: Sendable {
        public let issues: [Issue]
        public var isValid: Bool { issues.isEmpty }
    }

    /// Independently checks that a puzzle is well-formed, that its stored solution
    /// obeys the rules, and that the clues admit exactly that one solution.
    public static func validate(_ p: Puzzle) -> Report {
        let n = p.size
        guard n > 0, p.givens.count == n * n, p.solution.count == n * n else {
            return Report(issues: [.malformed("cell count")])
        }
        var issues: [Issue] = []

        let rulesOK: Bool
        switch p.kind {
        case .sudoku: rulesOK = n == 9 && Sudoku.isValidSolution(p.solution)
        case .futoshiki: rulesOK = Futoshiki.isValidSolution(n: n, p.solution, inequalities: p.inequalities)
        case .takuzu: rulesOK = Takuzu.isValidSolution(n: n, p.solution)
        case .nonogram:
            rulesOK = p.rowClues.count == n && p.columnClues.count == n
                && Nonogram.isValidSolution(n: n, p.solution, rows: p.rowClues, cols: p.columnClues)
        case .latinSquare: rulesOK = Futoshiki.isValidSolution(n: n, p.solution, inequalities: [])
        case .magicSquare: rulesOK = MagicSquare.isValidSolution(n: n, p.solution)
        case .maze: rulesOK = Maze.isValidSolution(n: n, p.solution, layout: p.layout ?? [])
        case .pegSolitaire: rulesOK = PegSolitaire.isWellFormed(p)
        case .shapeFit: rulesOK = ShapeFit.isValidSolution(n: n, p.solution, givens: p.givens)
        case .sowing: rulesOK = Sowing.isWellFormed(p)
        case .queens: rulesOK = Queens.isValidSolution(n: n, p.solution) && p.givens.allSatisfy { $0 == nil || $0 == 1 }
        case .mapColouring:
            rulesOK = MapColouring.isValidSolution(n: n, p.solution, layout: p.layout ?? [])
                && MapColouring.givensColourWholeRegions(p)
        case .knightsTour: rulesOK = KnightsTour.isValidSolution(n: n, p.solution)
        case .storehouseSowing: rulesOK = StorehouseSowing.isWellFormed(p)
        case .towerOfHanoi: rulesOK = TowerOfHanoi.isWellFormed(p)
        case .slidingTiles: rulesOK = SlidingTiles.isWellFormed(p)
        case .waterJugs: rulesOK = WaterJugs.isWellFormed(p)
        case .skyscrapers:
            rulesOK = p.rowClues.count == n && p.columnClues.count == n
                && Skyscrapers.isValidSolution(n: n, p.solution, rows: p.rowClues, cols: p.columnClues)
        case .kropki: rulesOK = Kropki.isValidSolution(n: n, p.solution, layout: p.layout ?? [])
        case .jigsawSudoku: rulesOK = JigsawSudoku.isValidSolution(n: n, p.solution, layout: p.layout ?? [])
        case .sumCages: rulesOK = SumCages.isValidSolution(n: n, p.solution, cages: p.cages ?? [])
        case .cageMath: rulesOK = CageMath.isValidSolution(n: n, p.solution, cages: p.cages ?? [])
        case .lightUp:
            let layout = p.layout ?? []
            rulesOK = LightUp.isValidSolution(n: n, p.solution, layout: layout)
                && p.givens.indices.allSatisfy { (p.givens[$0] != nil) == (layout[$0] != LightUp.white) && (p.givens[$0] ?? 0) == 0 }
        case .loneNumbers:
            rulesOK = LoneNumbers.isValidSolution(n: n, p.solution, numbers: p.layout ?? []) && p.givens.allSatisfy { $0 == nil }
        }
        if !rulesOK { issues.append(.solutionBreaksRules) }

        for i in 0..<(n * n) {
            if let g = p.givens[i], g != p.solution[i] {
                issues.append(.givensContradictSolution)
                break
            }
        }

        // A 5×5 magic square is too big to count every solution on a phone. Its proof of
        // uniqueness is a complete solve by forced deductions alone: each step is the only
        // possibility, so the answer it reaches is the only one.
        if p.kind == .magicSquare && n > MagicSquare.largestSearchedSize {
            if issues.isEmpty && !MagicSquare.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }) {
                issues.append(.requiresGuessing)
            }
            return Report(issues: issues)
        }

        let count: Int
        switch p.kind {
        case .sudoku: count = Sudoku.countSolutions(p.givens.map { $0 ?? 0 })
        case .futoshiki: count = Futoshiki.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, inequalities: p.inequalities)
        case .takuzu: count = Takuzu.countSolutions(p.givens.map { $0 ?? -1 }, n: n)
        case .nonogram: count = Nonogram.countSolutions(n: n, rows: p.rowClues, cols: p.columnClues)
        case .latinSquare: count = Futoshiki.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, inequalities: [])
        case .magicSquare: count = MagicSquare.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 })
        case .maze: count = Maze.countRoutes(n: n, layout: p.layout ?? [])
        case .shapeFit: count = ShapeFit.countSolutions(p)
        // Move-based puzzles have one finish but many ways to reach it. Proving solvable means
        // finding a way to reach that finish (within the move limit, for sowing).
        case .pegSolitaire: count = rulesOK && PegSolitaire.solve(p, entries: p.startEntries) != nil ? 1 : 0
        case .sowing: count = rulesOK && Sowing.isSolvable(p) ? 1 : 0
        case .queens: count = Queens.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 })
        case .mapColouring:
            let layout = p.layout ?? []
            count = rulesOK ? MapColouring.countSolutions(
                borders: MapColouring.borders(n: n, layout: layout),
                colour: MapColouring.regionColours(p.givens.map { $0 ?? 0 }, layout: layout)) : 0
        case .knightsTour: count = KnightsTour.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 })
        case .storehouseSowing: count = rulesOK && StorehouseSowing.isSolvable(p) ? 1 : 0
        case .towerOfHanoi: count = rulesOK && TowerOfHanoi.isSolvable(p) ? 1 : 0
        case .slidingTiles: count = rulesOK ? 1 : 0
        case .waterJugs: count = rulesOK && WaterJugs.isSolvable(p) ? 1 : 0
        case .skyscrapers:
            count = Skyscrapers.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, rows: p.rowClues, cols: p.columnClues)
        case .kropki: count = Kropki.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, layout: p.layout ?? [])
        case .jigsawSudoku:
            count = rulesOK ? JigsawSudoku.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, layout: p.layout ?? []) : 0
        case .sumCages:
            // Every level is generated to be solved by deductions alone, which also proves it has
            // one answer; a forced solve is much cheaper than searching a 9×9 cage grid.
            count = rulesOK && SumCages.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, cages: p.cages ?? []) ? 1 : 0
        case .cageMath: count = CageMath.countSolutions(n: n, grid: p.givens.map { $0 ?? 0 }, cages: p.cages ?? [])
        case .lightUp: count = rulesOK ? LightUp.countSolutions(LightUp.board(p)) : 0
        case .loneNumbers: count = rulesOK ? LoneNumbers.countSolutions(n: n, numbers: p.layout ?? []) : 0
        }
        if count == 0 { issues.append(.noSolution) }
        if count > 1 { issues.append(.multipleSolutions) }

        // A unique answer is necessary, but isn't enough for easy/medium; hard and expert may need deep deduction.
        if issues.isEmpty && p.difficulty < .hard {
            let logicOK: Bool
            switch p.kind {
            case .sudoku:
                logicOK = Sudoku.solvableWithSingles(p.givens.map { $0 ?? 0 })
            case .futoshiki:
                logicOK = Futoshiki.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, inequalities: p.inequalities)
            case .takuzu:
                logicOK = Takuzu.solvableByLogic(p.givens.map { $0 ?? -1 }, n: n)
            case .nonogram:
                logicOK = Nonogram.solvableByLineLogic(n: n, rows: p.rowClues, cols: p.columnClues)
            case .latinSquare:
                logicOK = Futoshiki.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, inequalities: [])
            case .magicSquare:
                logicOK = MagicSquare.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 })
            case .queens:
                logicOK = Queens.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 })
            case .mapColouring:
                let layout = p.layout ?? []
                logicOK = MapColouring.solvableByLogic(
                    borders: MapColouring.borders(n: n, layout: layout),
                    colour: MapColouring.regionColours(p.givens.map { $0 ?? 0 }, layout: layout))
            case .skyscrapers:
                logicOK = Skyscrapers.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, rows: p.rowClues, cols: p.columnClues)
            case .kropki:
                logicOK = Kropki.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, layout: p.layout ?? [])
            case .jigsawSudoku:
                logicOK = JigsawSudoku.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, layout: p.layout ?? [])
            case .sumCages:
                logicOK = true // checked above: the count is a forced solve
            case .cageMath:
                logicOK = CageMath.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 }, cages: p.cages ?? [])
            case .lightUp:
                logicOK = LightUp.solvableByLogic(LightUp.board(p))
            case .loneNumbers:
                logicOK = LoneNumbers.solvableByLogic(n: n, numbers: p.layout ?? [])
            case .knightsTour:
                logicOK = KnightsTour.solvableByLogic(n: n, grid: p.givens.map { $0 ?? 0 })
            case .maze:
                // Filling in dead ends always solves a perfect maze; no guessing is needed.
                logicOK = true
            case .pegSolitaire, .shapeFit, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles:
                // Planning puzzles: difficulty comes from board size, pieces and move limits.
                logicOK = true
            }
            if !logicOK { issues.append(.requiresGuessing) }
        }
        return Report(issues: issues)
    }
}

public enum Rules {
    /// Lengths of consecutive filled runs in a nonogram line (unknown/crossed count as empty).
    public static func runs(_ line: [Int?]) -> [Int] {
        Nonogram.clue(for: line.map { $0 ?? 0 })
    }

    /// True when a nonogram line's current marks can no longer satisfy its clue.
    public static func lineIsContradictory(clue: [Int], line: [Int?]) -> Bool {
        Nonogram.solveLine(clue, line.map { $0 ?? -1 }) == nil
    }

    /// Light up only: white cells lit by a bulb on the board.
    public static func litCells(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        p.kind == .lightUp ? LightUp.litCells(in: p, entries: entries) : []
    }

    /// Cells that currently break a rule, for highlighting in the UI.
    public static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        switch p.kind {
        case .sudoku: Sudoku.conflicts(entries)
        case .futoshiki: Futoshiki.conflicts(n: p.size, entries, inequalities: p.inequalities)
        case .takuzu: Takuzu.conflicts(n: p.size, entries)
        case .nonogram: Nonogram.conflicts(n: p.size, entries, rows: p.rowClues, cols: p.columnClues)
        case .latinSquare: Futoshiki.conflicts(n: p.size, entries, inequalities: [])
        case .magicSquare: MagicSquare.conflicts(n: p.size, entries)
        case .maze: Maze.conflicts(n: p.size, entries, layout: p.layout ?? [])
        case .shapeFit: ShapeFit.conflicts(in: p, entries: entries)
        case .queens: Queens.conflicts(n: p.size, entries)
        case .mapColouring: MapColouring.conflicts(in: p, entries: entries)
        case .knightsTour: KnightsTour.conflicts(n: p.size, entries)
        case .skyscrapers: Skyscrapers.conflicts(in: p, entries: entries)
        case .kropki: Kropki.conflicts(in: p, entries: entries)
        case .jigsawSudoku: JigsawSudoku.conflicts(in: p, entries: entries)
        case .sumCages: SumCages.conflicts(in: p, entries: entries)
        case .cageMath: CageMath.conflicts(in: p, entries: entries)
        case .lightUp: LightUp.conflicts(in: p, entries: entries)
        case .loneNumbers: LoneNumbers.conflicts(in: p, entries: entries)
        // Every move the board accepts is legal, so a move-based position never breaks a rule.
        case .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles: []
        }
    }

    /// The rule groups of a puzzle, as cell lists: rows, then columns, then (Sudoku only) boxes,
    /// (jigsaw sudoku) regions, (sum cages) boxes and then cages, or (magic squares only) the two
    /// long diagonals.
    public static func groups(of p: Puzzle) -> [[Int]] {
        let n = p.size
        // Mazes, move puzzles, shape fitting, maps, tours, light up and lone numbers have no lines to complete.
        switch p.kind {
        case .maze, .pegSolitaire, .shapeFit, .sowing, .mapColouring, .knightsTour, .storehouseSowing, .towerOfHanoi, .waterJugs,
             .lightUp, .loneNumbers, .slidingTiles: return []
        default: break
        }
        var groups = (0..<n).map { r in (0..<n).map { r * n + $0 } }
        groups += (0..<n).map { c in (0..<n).map { $0 * n + c } }
        if p.kind == .sudoku {
            for b in 0..<9 {
                let r0 = (b / 3) * 3, c0 = (b % 3) * 3
                groups.append((0..<9).map { (r0 + $0 / 3) * n + c0 + $0 % 3 })
            }
        }
        if p.kind == .jigsawSudoku { groups += Regions.groups(p.layout ?? []) }
        if p.kind == .sumCages { groups += SumCages.boxes(n) + (p.cages ?? []).map(\.cells) }
        if p.kind == .magicSquare {
            groups.append((0..<n).map { $0 * n + $0 })
            groups.append((0..<n).map { $0 * n + (n - 1 - $0) })
        }
        return groups
    }

    /// Indices into `groups(of:)` of the groups that are finished as far as the rules can
    /// tell: full and conflict-free, or for nonograms, a line whose filled runs match its clue.
    /// This never compares against the solution, so it reveals nothing that conflict
    /// highlighting doesn't already show.
    public static func completedGroups(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        // Shape fitting completes pieces rather than lines: index k is piece k + 1.
        if p.kind == .shapeFit { return ShapeFit.placedPieces(in: p, entries: entries) }
        // Queens complete a row or column by holding one queen that nothing attacks.
        if p.kind == .queens { return Queens.completedLines(n: p.size, entries) }
        let all = groups(of: p)
        var done = Set<Int>()
        if p.kind == .nonogram {
            let clues = p.rowClues + p.columnClues
            for (i, cells) in all.enumerated() where i < clues.count {
                let line = cells.map { entries[$0] }
                if runs(line) == clues[i] { done.insert(i) }
            }
            return done
        }
        let bad = conflicts(in: p, entries: entries)
        for (i, cells) in all.enumerated()
        where cells.allSatisfy({ entries[$0] != nil }) && cells.allSatisfy({ !bad.contains($0) }) {
            done.insert(i)
        }
        return done
    }
}
