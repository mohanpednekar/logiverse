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

/// Jigsaw Sudoku: a Latin square whose n irregular regions of n cells must also hold every
/// number once. `Puzzle.layout` holds each cell's region.
enum JigsawSudoku {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .easy: 6
        case .medium: 7
        case .hard: 8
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
                difficulty == .hard ? countSolutions(n: n, grid: g, layout: layout) == 1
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
    static func size(for difficulty: Difficulty) -> Int { difficulty == .hard ? 9 : 6 }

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
    static func rule(n: Int, cages: [Cage]) -> LatinCSP.Rule {
        { c in
            for cage in cages {
                let options = cage.cells.map { LatinCSP.values(c[$0], n: n) }
                var seen = [UInt16](repeating: 0, count: cage.cells.count)
                var chosen = [Int](repeating: 0, count: cage.cells.count)
                func fill(_ k: Int, _ sum: Int, _ used: UInt16) {
                    if sum > cage.target { return }
                    if k == cage.cells.count {
                        if sum == cage.target { for (i, v) in chosen.enumerated() { seen[i] |= 1 << v } }
                        return
                    }
                    for v in options[k] where used & (1 << v) == 0 {
                        chosen[k] = v
                        fill(k + 1, sum + v, used | (1 << v))
                    }
                }
                fill(0, 0, 0)
                for (i, cell) in cage.cells.enumerated() {
                    c[cell] &= seen[i]
                    if c[cell] == 0 { return false }
                }
            }
            return true
        }
    }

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
            let groups = Regions.cages(n: n, solution: solution, sizes: 2...(difficulty == .easy ? 3 : 4), distinct: true, rng: &rng)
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
