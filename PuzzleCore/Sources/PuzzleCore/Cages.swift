import Foundation

/// Shared pieces for grids cut into regions or cages.
enum Regions {
    static func neighbours(_ i: Int, n: Int) -> [Int] { MapColouring.neighbours(i, n: n) }

    /// Whether `cells` form one connected piece.
    static func isConnected(_ cells: Set<Int>, n: Int) -> Bool {
        guard let first = cells.first else { return true }
        var seen: Set<Int> = [first]
        var queue = [first]
        while let i = queue.popLast() {
            for j in neighbours(i, n: n) where cells.contains(j) && seen.insert(j).inserted { queue.append(j) }
        }
        return seen.count == cells.count
    }

    /// n connected regions of n cells each, made by starting from the rows and trading
    /// neighbouring cells between regions at random, keeping both regions connected.
    static func jigsaw(n: Int, rng: inout SeededRandom, trades: Int) -> [Int] {
        var region = (0..<(n * n)).map { $0 / n }
        var done = 0, attempts = 0
        while done < trades && attempts < trades * 40 {
            attempts += 1
            let a = rng.int(below: n * n)
            let around = neighbours(a, n: n).filter { region[$0] != region[a] }
            guard !around.isEmpty else { continue }
            let b = around[rng.int(below: around.count)]
            // Find a cell c of b's region next to a's region (not b) to keep sizes equal: a goes
            // to B, and c goes to A.
            let ra = region[a], rb = region[b]
            let candidates = (0..<(n * n)).filter { c in
                region[c] == rb && c != b && neighbours(c, n: n).contains { region[$0] == ra && $0 != a }
            }
            guard !candidates.isEmpty else { continue }
            let c = candidates[rng.int(below: candidates.count)]
            region[a] = rb
            region[c] = ra
            let cellsA = Set((0..<(n * n)).filter { region[$0] == ra })
            let cellsB = Set((0..<(n * n)).filter { region[$0] == rb })
            if isConnected(cellsA, n: n) && isConnected(cellsB, n: n) {
                done += 1
            } else {
                region[a] = ra
                region[c] = rb
            }
        }
        return region
    }

    /// Cells grouped by their region number.
    static func groups(_ layout: [Int]) -> [[Int]] { MapColouring.regionCells(layout) }

    /// Whether `layout` cuts an n×n grid into n connected regions of n cells.
    static func isJigsaw(n: Int, layout: [Int]) -> Bool {
        guard layout.count == n * n, layout.allSatisfy({ (0..<n).contains($0) }) else { return false }
        return groups(layout).count == n && groups(layout).allSatisfy { $0.count == n && isConnected(Set($0), n: n) }
    }

    /// Random connected cages covering the grid, most of `sizes` cells, none holding a repeated
    /// value of `solution` when `distinct` is set.
    static func cages(n: Int, solution: [Int], sizes: ClosedRange<Int>, distinct: Bool, rng: inout SeededRandom) -> [[Int]] {
        var cage = [Int](repeating: -1, count: n * n)
        var cages: [[Int]] = []
        for start in rng.shuffled(Array(0..<(n * n))) where cage[start] < 0 {
            let goal = sizes.lowerBound + rng.int(below: sizes.count)
            var cells = [start]
            cage[start] = cages.count
            while cells.count < goal {
                let options = cells.flatMap { neighbours($0, n: n) }.filter { c in
                    cage[c] < 0 && !(distinct && cells.contains { solution[$0] == solution[c] })
                }
                guard !options.isEmpty else { break }
                let pick = options[rng.int(below: options.count)]
                cage[pick] = cages.count
                cells.append(pick)
            }
            cages.append(cells)
        }
        // Fold single cells into a neighbouring cage where they fit, so few cages are trivial.
        for k in cages.indices where cages[k].count == 1 {
            let cell = cages[k][0]
            let target = neighbours(cell, n: n).map { cage[$0] }.first { other in
                other != k && cages[other].count >= 1 && cages[other].count < sizes.upperBound + 1
                    && !(distinct && cages[other].contains { solution[$0] == solution[cell] })
            }
            if let other = target {
                cages[other].append(cell)
                cages[k] = []
                cage[cell] = other
            }
        }
        return cages.filter { !$0.isEmpty }.map { $0.sorted() }
    }
}

extension Regions {
    /// Whether `values` (in the order of `cage.cells`) make the cage's target with its operation.
    static func makesTarget(_ values: [Int], _ cage: Cage) -> Bool {
        switch cage.operation {
        case .add: return values.reduce(0, +) == cage.target
        case .multiply: return values.reduce(1, *) == cage.target
        case .subtract:
            return values.count == 2 && abs(values[0] - values[1]) == cage.target
        case .divide:
            guard values.count == 2, let lo = values.min(), let hi = values.max(), lo > 0 else { return false }
            return hi % lo == 0 && hi / lo == cage.target
        }
    }

    /// The cage rule: keep a number in a cell only if some way of filling the whole cage uses it
    /// there, makes the target, and repeats no number in a row or column (or, with `distinct`,
    /// anywhere in the cage).
    static func cageRule(n: Int, cages: [Cage], distinct: Bool) -> LatinCSP.Rule {
        { c in
            for cage in cages {
                let cells = cage.cells
                let options = cells.map { LatinCSP.values(c[$0], n: n) }
                var seen = [UInt16](repeating: 0, count: cells.count)
                var chosen = [Int](repeating: 0, count: cells.count)
                func fits(_ k: Int, _ v: Int) -> Bool {
                    for j in 0..<k where chosen[j] == v {
                        if distinct || cells[j] / n == cells[k] / n || cells[j] % n == cells[k] % n { return false }
                    }
                    return true
                }
                func fill(_ k: Int, _ acc: Int) {
                    switch cage.operation {
                    case .add where acc > cage.target: return
                    case .multiply where acc > cage.target || cage.target % acc != 0: return
                    default: break
                    }
                    if k == cells.count {
                        if makesTarget(chosen, cage) { for (i, v) in chosen.enumerated() { seen[i] |= 1 << v } }
                        return
                    }
                    for v in options[k] where fits(k, v) {
                        chosen[k] = v
                        fill(k + 1, cage.operation == .multiply ? acc * v : acc + v)
                    }
                }
                fill(0, cage.operation == .multiply ? 1 : 0)
                for (i, cell) in cells.enumerated() {
                    c[cell] &= seen[i]
                    if c[cell] == 0 { return false }
                }
            }
            return true
        }
    }

    /// Cells of cages that are full but miss their target, or (for sums and products) already
    /// went past it.
    static func brokenCages(_ cages: [Cage], entries: [Int?]) -> Set<Int> {
        var bad = Set<Int>()
        for cage in cages {
            let values = cage.cells.compactMap { entries[$0] }
            let filled = cage.cells.filter { entries[$0] != nil }
            if values.count == cage.cells.count {
                if !makesTarget(values, cage) { bad.formUnion(filled) }
            } else if cage.operation == .add && values.reduce(0, +) >= cage.target && !values.isEmpty {
                bad.formUnion(filled)
            } else if cage.operation == .multiply, !values.isEmpty {
                let product = values.reduce(1, *)
                if product > cage.target || cage.target % product != 0 { bad.formUnion(filled) }
            }
        }
        return bad
    }
}

/// Cage Math (known as KenKen): a Latin square cut into cages. Each cage shows a target and an
/// operation; its numbers must make the target with that operation (for − and ÷, the larger
/// number goes first). Numbers may repeat in a cage if they don't share a row or column.
enum CageMath {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 4
        case .medium: 5
        case .hard: 6
        case .expert: 7
        }
    }

    static func rule(n: Int, cages: [Cage]) -> LatinCSP.Rule { Regions.cageRule(n: n, cages: cages, distinct: false) }

    static func check(n: Int, cages: [Cage]) -> ([Int]) -> Bool {
        { s in LatinCSP.isLatin(n: n, s) && cages.allSatisfy { Regions.makesTarget($0.cells.map { s[$0] }, $0) } }
    }

    static func isValidSolution(n: Int, _ s: [Int], cages: [Cage]) -> Bool {
        s.count == n * n && SumCages.coversGrid(n: n, cages: cages)
            && cages.allSatisfy { $0.operation == .add || $0.operation == .multiply || $0.cells.count == 2 }
            && check(n: n, cages: cages)(s)
    }

    static func countSolutions(n: Int, grid: [Int], cages: [Cage], limit: Int = 2) -> Int {
        LatinCSP.countSolutions(n: n, grid: grid, rule: rule(n: n, cages: cages), check: check(n: n, cages: cages), limit: limit)
    }

    static func solvableByLogic(n: Int, grid: [Int], cages: [Cage]) -> Bool {
        LatinCSP.solvableByLogic(n: n, grid: grid, rule: rule(n: n, cages: cages), check: check(n: n, cages: cages))
    }

    /// Picks an operation for a group of cells: − and ÷ only for pairs (÷ only when it divides
    /// evenly), + and × for any size. Easy grids use + and − only; a single cell just shows its
    /// number.
    static func cage(_ cells: [Int], solution: [Int], difficulty: Difficulty, rng: inout SeededRandom) -> Cage {
        let values = cells.map { solution[$0] }
        var ops: [Cage.Operation] = [.add]
        if values.count == 2 { ops.append(.subtract) }
        if difficulty > .easy && values.count > 1 {
            ops.append(.multiply)
            if values.count == 2, let lo = values.min(), let hi = values.max(), hi % lo == 0 { ops.append(.divide) }
        }
        let op = ops[rng.int(below: ops.count)]
        let target: Int
        switch op {
        case .add: target = values.reduce(0, +)
        case .multiply: target = values.reduce(1, *)
        case .subtract: target = abs(values[0] - values[1])
        case .divide: target = values.max()! / values.min()!
        }
        return Cage(cells: cells, target: target, operation: op)
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let noRule: LatinCSP.Rule = { _ in true }
        func ok(_ g: [Int], _ cages: [Cage]) -> Bool {
            difficulty >= .hard ? countSolutions(n: n, grid: g, cages: cages) == 1 : solvableByLogic(n: n, grid: g, cages: cages)
        }
        var attempt = 0
        while true {
            attempt += 1
            guard let solution = LatinCSP.randomSolution(n: n, grid: [Int](repeating: 0, count: n * n), rule: noRule,
                                                         check: { LatinCSP.isLatin(n: n, $0) }, rng: &rng) else { continue }
            let groups = Regions.cages(n: n, solution: solution, sizes: 1...(difficulty <= .easy ? 2 : 3), distinct: false, rng: &rng)
            let cages = groups.map { cage($0, solution: solution, difficulty: difficulty, rng: &rng) }
            let empty = [Int](repeating: 0, count: n * n)
            if ok(empty, cages) {
                return Puzzle(kind: .cageMath, difficulty: difficulty, seed: seed, size: n,
                              givens: empty.map { _ in nil }, solution: solution, cages: cages)
            }
            // Most seeds find cages that decide the grid alone within a few tries; past that, give
            // the fewest numbers needed so every level still ends.
            guard attempt >= 25 else { continue }
            var grid = empty
            for i in rng.shuffled(Array(0..<(n * n))) where !ok(grid, cages) { grid[i] = solution[i] }
            grid = LatinCSP.thin(grid, rng: &rng) { ok($0, cages) }
            return Puzzle(kind: .cageMath, difficulty: difficulty, seed: seed, size: n,
                          givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution, cages: cages)
        }
    }

    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        LatinCSP.repeats(n: p.size, entries).union(Regions.brokenCages(p.cages ?? [], entries: entries))
    }
}

/// Jigsaw Sudoku: a Latin square whose n irregular regions of n cells must also hold every
/// number once. `Puzzle.layout` holds each cell's region.
enum JigsawSudoku {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 6
        case .medium: 7
        case .hard: 8
        case .expert: 9
        }
    }

    static func units(n: Int, layout: [Int]) -> [[Int]] { LatinCSP.lines(n) + Regions.groups(layout) }

    static let noRule: LatinCSP.Rule = { _ in true }

    static func check(n: Int, layout: [Int]) -> ([Int]) -> Bool {
        { s in units(n: n, layout: layout).allSatisfy { Set($0.map { s[$0] }).count == n } }
    }

    static func isValidSolution(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        s.count == n * n && s.allSatisfy { (1...n).contains($0) } && Regions.isJigsaw(n: n, layout: layout)
            && check(n: n, layout: layout)(s)
    }

    static func countSolutions(n: Int, grid: [Int], layout: [Int], limit: Int = 2) -> Int {
        LatinCSP.countSolutions(n: n, grid: grid, units: units(n: n, layout: layout), rule: noRule,
                                check: check(n: n, layout: layout), limit: limit)
    }

    static func solvableByLogic(n: Int, grid: [Int], layout: [Int]) -> Bool {
        LatinCSP.solvableByLogic(n: n, grid: grid, units: units(n: n, layout: layout), rule: noRule,
                                 check: check(n: n, layout: layout))
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        while true {
            let layout = Regions.jigsaw(n: n, rng: &rng, trades: n * n * 3)
            guard let solution = LatinCSP.randomSolution(n: n, grid: [Int](repeating: 0, count: n * n),
                                                         units: units(n: n, layout: layout), rule: noRule,
                                                         check: check(n: n, layout: layout), rng: &rng) else { continue }
            let grid = LatinCSP.thin(solution, rng: &rng) { g in
                difficulty >= .hard ? countSolutions(n: n, grid: g, layout: layout) == 1
                    : solvableByLogic(n: n, grid: g, layout: layout)
            }
            return Puzzle(kind: .jigsawSudoku, difficulty: difficulty, seed: seed, size: n,
                          givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution, layout: layout)
        }
    }

    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var bad = LatinCSP.repeats(n: n, entries)
        for region in Regions.groups(p.layout ?? []) {
            var seen: [Int: [Int]] = [:]
            for c in region { if let v = entries[c] { seen[v, default: []].append(c) } }
            for (_, cells) in seen where cells.count > 1 { bad.formUnion(cells) }
        }
        return bad
    }
}

/// Sum Cages (known as killer sudoku): a sudoku whose cells are grouped into cages. Each cage's
/// numbers add up to the total in its corner and never repeat within it. 6×6 grids use 2×3
/// boxes, 9×9 grids 3×3 boxes. There may be no given numbers at all.
enum SumCages {
    static func size(for difficulty: Difficulty) -> Int { difficulty >= .hard ? 9 : 6 }

    /// Box height and width for an n×n grid.
    static func box(_ n: Int) -> (rows: Int, columns: Int) { n == 9 ? (3, 3) : (2, 3) }

    static func boxes(_ n: Int) -> [[Int]] {
        let (h, w) = box(n)
        var out: [[Int]] = []
        for br in 0..<(n / h) {
            for bc in 0..<(n / w) {
                out.append((0..<h).flatMap { r in (0..<w).map { c in (br * h + r) * n + bc * w + c } })
            }
        }
        return out
    }

    static func units(_ n: Int) -> [[Int]] { LatinCSP.lines(n) + boxes(n) }

    /// The cage rule: keep each number only if some way of filling its cage (no repeats,
    /// right total) uses it there.
    static func rule(n: Int, cages: [Cage]) -> LatinCSP.Rule { Regions.cageRule(n: n, cages: cages, distinct: true) }

    static func cagesHold(_ s: [Int], cages: [Cage]) -> Bool {
        cages.allSatisfy { cage in
            let values = cage.cells.map { s[$0] }
            return cage.operation == .add && values.reduce(0, +) == cage.target && Set(values).count == values.count
        }
    }

    static func check(n: Int, cages: [Cage]) -> ([Int]) -> Bool {
        { s in units(n).allSatisfy { Set($0.map { s[$0] }).count == n } && cagesHold(s, cages: cages) }
    }

    static func coversGrid(n: Int, cages: [Cage]) -> Bool {
        let cells = cages.flatMap(\.cells)
        return cells.count == n * n && Set(cells) == Set(0..<(n * n))
            && cages.allSatisfy { Regions.isConnected(Set($0.cells), n: n) }
    }

    static func isValidSolution(n: Int, _ s: [Int], cages: [Cage]) -> Bool {
        (n == 6 || n == 9) && s.count == n * n && s.allSatisfy { (1...n).contains($0) }
            && coversGrid(n: n, cages: cages) && check(n: n, cages: cages)(s)
    }

    static func countSolutions(n: Int, grid: [Int], cages: [Cage], limit: Int = 2) -> Int {
        LatinCSP.countSolutions(n: n, grid: grid, units: units(n), rule: rule(n: n, cages: cages),
                                check: check(n: n, cages: cages), limit: limit)
    }

    static func solvableByLogic(n: Int, grid: [Int], cages: [Cage]) -> Bool {
        LatinCSP.solvableByLogic(n: n, grid: grid, units: units(n), rule: rule(n: n, cages: cages),
                                 check: check(n: n, cages: cages))
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let noRule: LatinCSP.Rule = { _ in true }
        let latin: ([Int]) -> Bool = { s in units(n).allSatisfy { Set($0.map { s[$0] }).count == n } }
        while true {
            guard let solution = LatinCSP.randomSolution(n: n, grid: [Int](repeating: 0, count: n * n), units: units(n),
                                                         rule: noRule, check: latin, rng: &rng) else { continue }
            let groups = Regions.cages(n: n, solution: solution, sizes: 2...(difficulty <= .easy ? 3 : difficulty == .expert ? 5 : 4), distinct: true, rng: &rng)
            let cages = groups.map { Cage(cells: $0, target: $0.map { solution[$0] }.reduce(0, +), operation: .add) }
            // Logic alone always decides the grid, so every level has one answer. Add numbers only
            // where the cages alone don't, then take away any that turn out not to be needed.
            var grid = [Int](repeating: 0, count: n * n)
            for i in rng.shuffled(Array(0..<(n * n))) where !solvableByLogic(n: n, grid: grid, cages: cages) {
                grid[i] = solution[i]
            }
            grid = LatinCSP.thin(grid, rng: &rng) { solvableByLogic(n: n, grid: $0, cages: cages) }
            return Puzzle(kind: .sumCages, difficulty: difficulty, seed: seed, size: n,
                          givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution, cages: cages)
        }
    }

    /// Repeats in a row, column, box or cage, and full cages with the wrong total.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var bad = Set<Int>()
        for unit in units(n) + (p.cages ?? []).map(\.cells) {
            var seen: [Int: [Int]] = [:]
            for c in unit { if let v = entries[c] { seen[v, default: []].append(c) } }
            for (_, cells) in seen where cells.count > 1 { bad.formUnion(cells) }
        }
        for cage in p.cages ?? [] {
            let values = cage.cells.compactMap { entries[$0] }
            let sum = values.reduce(0, +)
            if sum > cage.target || (values.count == cage.cells.count && sum != cage.target) {
                bad.formUnion(cage.cells.filter { entries[$0] != nil })
            }
        }
        return bad
    }
}
