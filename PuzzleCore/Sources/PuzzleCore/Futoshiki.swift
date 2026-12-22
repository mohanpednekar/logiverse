import Foundation

/// Futoshiki: an N×N Latin square with inequality constraints between neighbours.
/// Internally `0` marks an empty cell.
enum Futoshiki {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 4
        case .medium: 5
        case .hard: 6
        case .expert: 7
        }
    }

    struct Constraints {
        let n: Int
        /// For each cell, the cells that must be greater / smaller than it.
        var greaterThanMe: [[Int]]
        var lessThanMe: [[Int]]

        init(n: Int, inequalities: [Inequality]) {
            self.n = n
            greaterThanMe = Array(repeating: [], count: n * n)
            lessThanMe = Array(repeating: [], count: n * n)
            for q in inequalities {
                greaterThanMe[q.less].append(q.greater)
                lessThanMe[q.greater].append(q.less)
            }
        }
    }

    // MARK: Solver

    static func countSolutions(n: Int, grid: [Int], inequalities: [Inequality], limit: Int = 2) -> Int {
        let cons = Constraints(n: n, inequalities: inequalities)
        var g = grid
        var rows = [UInt16](repeating: 0, count: n)
        var cols = rows
        for i in 0..<(n * n) where g[i] != 0 {
            let bit = UInt16(1) << g[i]
            if rows[i / n] & bit != 0 || cols[i % n] & bit != 0 { return 0 }
            rows[i / n] |= bit; cols[i % n] |= bit
        }
        for q in inequalities where g[q.less] != 0 && g[q.greater] != 0 && g[q.less] >= g[q.greater] {
            return 0
        }
        var count = 0
        var noRandom: SeededRandom? = nil
        search(n, cons, &g, &rows, &cols, &count, limit, &noRandom)
        return count
    }

    static func randomLatinSquare(n: Int, rng: inout SeededRandom) -> [Int] {
        let cons = Constraints(n: n, inequalities: [])
        var g = [Int](repeating: 0, count: n * n)
        var rows = [UInt16](repeating: 0, count: n)
        var cols = rows
        var count = 0
        var r: SeededRandom? = rng
        search(n, cons, &g, &rows, &cols, &count, 1, &r)
        rng = r!
        return g
    }

    static func candidates(_ i: Int, _ n: Int, _ cons: Constraints, _ g: [Int], _ rows: [UInt16], _ cols: [UInt16]) -> UInt16 {
        let full = UInt16((1 << (n + 1)) - 2)
        var mask = full & ~(rows[i / n] | cols[i % n])
        // Values must be below every assigned greater neighbour and above every assigned smaller one.
        // Unassigned neighbours still bound the range by one.
        var hi = n, lo = 1
        for j in cons.greaterThanMe[i] { hi = min(hi, g[j] != 0 ? g[j] - 1 : n - 1) }
        for j in cons.lessThanMe[i] { lo = max(lo, g[j] != 0 ? g[j] + 1 : 2) }
        if lo > hi { return 0 }
        var range: UInt16 = 0
        for v in lo...hi { range |= UInt16(1) << v }
        mask &= range
        return mask
    }

    private static func search(
        _ n: Int, _ cons: Constraints, _ g: inout [Int], _ rows: inout [UInt16], _ cols: inout [UInt16],
        _ count: inout Int, _ limit: Int, _ rng: inout SeededRandom?
    ) {
        var best = -1, bestMask: UInt16 = 0, bestCount = Int.max
        for i in 0..<(n * n) where g[i] == 0 {
            let mask = candidates(i, n, cons, g, rows, cols)
            let c = mask.nonzeroBitCount
            if c < bestCount {
                best = i; bestMask = mask; bestCount = c
                if c <= 1 { break }
            }
        }
        if best == -1 { count += 1; return }
        if bestCount == 0 { return }
        var values = (1...n).filter { bestMask & (UInt16(1) << $0) != 0 }
        rng?.shuffle(&values)
        let r = best / n, c = best % n
        for v in values {
            let bit = UInt16(1) << v
            g[best] = v; rows[r] |= bit; cols[c] |= bit
            search(n, cons, &g, &rows, &cols, &count, limit, &rng)
            if count >= limit { return }
            g[best] = 0; rows[r] &= ~bit; cols[c] &= ~bit
        }
    }

    /// Human-style forced moves: candidates constrained by rows, columns and
    /// inequalities, then naked or hidden singles. No branch is ever guessed.
    static func solvableByLogic(n: Int, grid: [Int], inequalities: [Inequality]) -> Bool {
        let cons = Constraints(n: n, inequalities: inequalities)
        var g = grid
        while true {
            var rows = [UInt16](repeating: 0, count: n)
            var cols = rows
            for i in 0..<(n * n) where g[i] != 0 {
                guard (1...n).contains(g[i]) else { return false }
                let bit = UInt16(1) << g[i]
                if rows[i / n] & bit != 0 || cols[i % n] & bit != 0 { return false }
                rows[i / n] |= bit; cols[i % n] |= bit
            }
            for q in inequalities where g[q.less] != 0 && g[q.greater] != 0 && g[q.less] >= g[q.greater] {
                return false
            }
            if !g.contains(0) { return isValidSolution(n: n, g, inequalities: inequalities) }

            var masks = [UInt16](repeating: 0, count: n * n)
            for i in 0..<(n * n) where g[i] == 0 {
                masks[i] = candidates(i, n, cons, g, rows, cols)
                if masks[i] == 0 { return false }
            }
            // Naked single.
            if let cell = masks.firstIndex(where: { $0.nonzeroBitCount == 1 }) {
                g[cell] = masks[cell].trailingZeroBitCount
                continue
            }
            // Hidden single: an unused number has only one legal place in a line.
            var forced: (cell: Int, value: Int)?
            for k in 0..<n {
                for (line, used) in [
                    ((0..<n).map { k * n + $0 }, rows[k]),
                    ((0..<n).map { $0 * n + k }, cols[k])
                ] {
                    for v in 1...n where used & (UInt16(1) << v) == 0 {
                        let places = line.filter { masks[$0] & (UInt16(1) << v) != 0 }
                        if places.isEmpty { return false }
                        if places.count == 1 && forced == nil {
                            forced = (places[0], v)
                        }
                    }
                }
            }
            guard let forced else { return false }
            g[forced.cell] = forced.value
        }
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = randomLatinSquare(n: n, rng: &rng)

        // Every orthogonally adjacent pair, oriented by the solution.
        var all: [Inequality] = []
        for r in 0..<n {
            for c in 0..<n {
                let i = r * n + c
                for j in [c + 1 < n ? i + 1 : -1, r + 1 < n ? i + n : -1] where j >= 0 {
                    all.append(solution[i] < solution[j] ? Inequality(less: i, greater: j) : Inequality(less: j, greater: i))
                }
            }
        }
        let fraction: Double
        let minGivens: Int
        switch difficulty {
        case .beginner, .easy: fraction = 0.5; minGivens = 3
        case .medium: fraction = 0.4; minGivens = 2
        case .hard: fraction = 0.35; minGivens = 0
        case .expert: fraction = 0.3; minGivens = 0
        }
        rng.shuffle(&all)
        var inequalities = Array(all.prefix(max(1, Int(Double(all.count) * fraction))))

        var grid = solution
        var givens = n * n
        for i in rng.shuffled(Array(0..<(n * n))) {
            if givens <= minGivens { break }
            let saved = grid[i]
            grid[i] = 0
            let acceptable = difficulty >= .hard
                ? countSolutions(n: n, grid: grid, inequalities: inequalities) == 1
                : solvableByLogic(n: n, grid: grid, inequalities: inequalities)
            if acceptable {
                givens -= 1
            } else {
                grid[i] = saved
            }
        }

        // On hard, also strip any redundant signs to make every clue count.
        if difficulty >= .hard {
            for q in rng.shuffled(inequalities) where inequalities.count > 1 {
                let trial = inequalities.filter { $0 != q }
                if countSolutions(n: n, grid: grid, inequalities: trial) == 1 { inequalities = trial }
            }
        }
        inequalities.sort { ($0.less, $0.greater) < ($1.less, $1.greater) }

        return Puzzle(
            kind: .futoshiki, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution, inequalities: inequalities
        )
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int], inequalities: [Inequality]) -> Bool {
        guard s.count == n * n, s.allSatisfy({ (1...n).contains($0) }) else { return false }
        for k in 0..<n {
            if Set((0..<n).map { s[k * n + $0] }).count != n { return false }
            if Set((0..<n).map { s[$0 * n + k] }).count != n { return false }
        }
        return inequalities.allSatisfy { s[$0.less] < s[$0.greater] }
    }

    static func conflicts(n: Int, _ entries: [Int?], inequalities: [Inequality]) -> Set<Int> {
        var bad = Set<Int>()
        for k in 0..<n {
            for line in [(0..<n).map { k * n + $0 }, (0..<n).map { $0 * n + k }] {
                var seen: [Int: [Int]] = [:]
                for i in line { if let v = entries[i] { seen[v, default: []].append(i) } }
                for cells in seen.values where cells.count > 1 { bad.formUnion(cells) }
            }
        }
        for q in inequalities {
            if let a = entries[q.less], let b = entries[q.greater], a >= b { bad.insert(q.less); bad.insert(q.greater) }
        }
        return bad
    }
}
