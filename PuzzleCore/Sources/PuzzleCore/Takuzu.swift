import Foundation

/// Takuzu (a.k.a. Binairo): fill an even-sized grid with 0s and 1s.
/// Internally `-1` marks an empty cell.
enum Takuzu {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 6
        case .medium: 8
        case .hard: 10
        case .expert: 12
        }
    }

    static func lines(_ n: Int) -> [[Int]] {
        (0..<n).map { r in (0..<n).map { r * n + $0 } } + (0..<n).map { c in (0..<n).map { $0 * n + c } }
    }

    // MARK: Propagation

    /// Applies the forced-move rules (pairs, gaps, full counts) until nothing changes.
    /// Returns false on contradiction.
    static func propagate(_ g: inout [Int], n: Int, lines: [[Int]]) -> Bool {
        let half = n / 2
        var changed = true
        while changed {
            changed = false
            for line in lines {
                var zeros = 0, ones = 0
                for i in line { if g[i] == 0 { zeros += 1 } else if g[i] == 1 { ones += 1 } }
                if zeros > half || ones > half { return false }
                // Count completion.
                if zeros == half || ones == half, zeros + ones < n {
                    let fill = zeros == half ? 1 : 0
                    for i in line where g[i] == -1 { g[i] = fill }
                    changed = true
                    continue
                }
                // Triples: xx_ , _xx , x_x force the opposite symbol.
                for k in 0..<(n - 2) {
                    let a = line[k], b = line[k + 1], c = line[k + 2]
                    let va = g[a], vb = g[b], vc = g[c]
                    if va != -1, va == vb, va == vc { return false }
                    if va != -1, va == vb, vc == -1 { g[c] = 1 - va; changed = true }
                    else if vb != -1, vb == vc, va == -1 { g[a] = 1 - vb; changed = true }
                    else if va != -1, va == vc, vb == -1 { g[b] = 1 - va; changed = true }
                }
            }
        }
        return uniqueLinesOK(g, n: n)
    }

    /// Completed rows must be pairwise distinct, as must completed columns.
    static func uniqueLinesOK(_ g: [Int], n: Int) -> Bool {
        var rowSet = Set<[Int]>(), colSet = Set<[Int]>()
        for k in 0..<n {
            let row = (0..<n).map { g[k * n + $0] }
            if !row.contains(-1), !rowSet.insert(row).inserted { return false }
            let col = (0..<n).map { g[$0 * n + k] }
            if !col.contains(-1), !colSet.insert(col).inserted { return false }
        }
        return true
    }

    // MARK: Solver

    static func countSolutions(_ grid: [Int], n: Int, limit: Int = 2) -> Int {
        var count = 0
        var noRandom: SeededRandom? = nil
        var solution: [Int] = []
        search(grid, n: n, lines: lines(n), &count, limit, &noRandom, &solution)
        return count
    }

    static func randomSolution(n: Int, rng: inout SeededRandom) -> [Int] {
        var count = 0
        var r: SeededRandom? = rng
        var solution: [Int] = []
        search([Int](repeating: -1, count: n * n), n: n, lines: lines(n), &count, 1, &r, &solution)
        rng = r!
        return solution
    }

    private static func search(
        _ grid: [Int], n: Int, lines: [[Int]], _ count: inout Int, _ limit: Int,
        _ rng: inout SeededRandom?, _ solution: inout [Int]
    ) {
        var g = grid
        guard propagate(&g, n: n, lines: lines) else { return }
        guard let cell = g.firstIndex(of: -1) else {
            count += 1
            solution = g
            return
        }
        var values = [0, 1]
        rng?.shuffle(&values)
        for v in values {
            g[cell] = v
            search(g, n: n, lines: lines, &count, limit, &rng, &solution)
            if count >= limit { return }
        }
    }

    /// True if forced-move logic alone completes the grid (no guessing needed).
    static func solvableByLogic(_ grid: [Int], n: Int) -> Bool {
        var g = grid
        return propagate(&g, n: n, lines: lines(n)) && !g.contains(-1)
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = randomSolution(n: n, rng: &rng)

        let keepFraction: Double
        let needsLogic: Bool
        switch difficulty {
        case .beginner, .easy: keepFraction = 0.45; needsLogic = true
        case .medium: keepFraction = 0.32; needsLogic = true
        case .hard, .expert: keepFraction = 0.0; needsLogic = false
        }
        let target = Int(Double(n * n) * keepFraction)

        var grid = solution
        var givens = n * n
        for i in rng.shuffled(Array(0..<(n * n))) {
            if givens <= target { break }
            let saved = grid[i]
            grid[i] = -1
            let ok = needsLogic ? solvableByLogic(grid, n: n) : countSolutions(grid, n: n) == 1
            if ok { givens -= 1 } else { grid[i] = saved }
        }

        return Puzzle(
            kind: .takuzu, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == -1 ? nil : $0 }, solution: solution
        )
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int]) -> Bool {
        guard s.count == n * n, n % 2 == 0, s.allSatisfy({ $0 == 0 || $0 == 1 }) else { return false }
        for line in lines(n) {
            if line.filter({ s[$0] == 1 }).count != n / 2 { return false }
            for k in 0..<(n - 2) where s[line[k]] == s[line[k + 1]] && s[line[k]] == s[line[k + 2]] { return false }
        }
        return uniqueLinesOK(s, n: n)
    }

    static func conflicts(n: Int, _ entries: [Int?]) -> Set<Int> {
        var bad = Set<Int>()
        let g = entries.map { $0 ?? -1 }
        for line in lines(n) {
            for k in 0..<(n - 2) {
                let a = line[k], b = line[k + 1], c = line[k + 2]
                if g[a] != -1, g[a] == g[b], g[a] == g[c] { bad.formUnion([a, b, c]) }
            }
            for v in [0, 1] {
                let cells = line.filter { g[$0] == v }
                if cells.count > n / 2 { bad.formUnion(cells) }
            }
        }
        // Identical completed lines.
        let all = lines(n)
        for offset in [0, n] {
            let group = Array(all[offset..<(offset + n)])
            for a in 0..<n {
                for b in (a + 1)..<n {
                    let la = group[a].map { g[$0] }, lb = group[b].map { g[$0] }
                    if !la.contains(-1), la == lb { bad.formUnion(group[a]); bad.formUnion(group[b]) }
                }
            }
        }
        return bad
    }
}
