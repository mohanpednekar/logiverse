import Foundation

/// Magic squares: place 1...N² once each so that every row, column and both long diagonals
/// add up to the magic constant N(N²+1)/2. Internally `0` marks an empty cell.
///
/// Sizes stay at 3×3 and 4×4: there are 8 magic squares of order 3 and 7,040 of order 4
/// (counting rotations and reflections), so the full search stays small enough to prove
/// every puzzle unique on device.
enum MagicSquare {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .easy: 3
        case .medium, .hard: 4
        }
    }

    static func constant(_ n: Int) -> Int { n * (n * n + 1) / 2 }

    /// Rows, columns, then the main and anti diagonals.
    static func lines(_ n: Int) -> [[Int]] {
        var lines = (0..<n).map { r in (0..<n).map { r * n + $0 } }
        lines += (0..<n).map { c in (0..<n).map { $0 * n + c } }
        lines.append((0..<n).map { $0 * n + $0 })
        lines.append((0..<n).map { $0 * n + (n - 1 - $0) })
        return lines
    }

    /// Shared state for the solver and the logic grader.
    private struct Board {
        let n: Int
        let magic: Int
        let lines: [[Int]]
        /// For each cell, the indices of the lines through it.
        let linesOf: [[Int]]
        var g: [Int]
        var used: UInt32 = 0

        init?(n: Int, grid: [Int]) {
            self.n = n
            magic = MagicSquare.constant(n)
            lines = MagicSquare.lines(n)
            var linesOf = [[Int]](repeating: [], count: n * n)
            for (k, line) in lines.enumerated() { for c in line { linesOf[c].append(k) } }
            self.linesOf = linesOf
            g = grid
            for v in grid where v != 0 {
                guard (1...(n * n)).contains(v), used & (1 << v) == 0 else { return nil }
                used |= 1 << v
            }
        }

        var unused: [Int] { (1...(n * n)).filter { used & (1 << $0) == 0 } }

        mutating func place(_ cell: Int, _ v: Int) {
            g[cell] = v
            used |= 1 << v
        }

        /// Sum and empty cells of a line.
        func status(_ k: Int) -> (sum: Int, empty: [Int]) {
            var sum = 0
            var empty: [Int] = []
            for c in lines[k] { if g[c] == 0 { empty.append(c) } else { sum += g[c] } }
            return (sum, empty)
        }

        /// Whether `need` can be made from `k` distinct values of `pool` (sorted ascending).
        static func reachable(_ need: Int, k: Int, pool: [Int]) -> Bool {
            if k == 0 { return need == 0 }
            guard pool.count >= k else { return false }
            let low = pool.prefix(k).reduce(0, +)
            let high = pool.suffix(k).reduce(0, +)
            return low <= need && need <= high
        }

        /// Every line can still reach the magic constant (a necessary condition).
        func feasible() -> Bool {
            let pool = unused
            for k in lines.indices {
                let (sum, empty) = status(k)
                if !Board.reachable(magic - sum, k: empty.count, pool: pool) { return false }
            }
            return true
        }

        /// Values that could go in an empty cell without making one of its lines impossible.
        func candidates(_ cell: Int) -> [Int] {
            let pool = unused
            return pool.filter { v in
                let rest = pool.filter { $0 != v }
                return linesOf[cell].allSatisfy { k in
                    let (sum, empty) = status(k)
                    return Board.reachable(magic - sum - v, k: empty.count - 1, pool: rest)
                }
            }
        }

        /// Fills every cell that is the last gap in a line. Returns false on contradiction.
        mutating func fillLastGaps() -> Bool {
            var changed = true
            while changed {
                changed = false
                for k in lines.indices {
                    let (sum, empty) = status(k)
                    if empty.isEmpty {
                        if sum != magic { return false }
                    } else if empty.count == 1 {
                        let v = magic - sum
                        guard (1...(n * n)).contains(v), used & (1 << v) == 0 else { return false }
                        place(empty[0], v)
                        changed = true
                    }
                }
            }
            return true
        }
    }

    // MARK: Solver

    static func countSolutions(n: Int, grid: [Int], limit: Int = 2) -> Int {
        guard grid.count == n * n, let board = Board(n: n, grid: grid) else { return 0 }
        var count = 0
        var noRandom: SeededRandom? = nil
        var solution: [Int] = []
        search(board, &count, limit, &noRandom, &solution)
        return count
    }

    static func randomSolution(n: Int, rng: inout SeededRandom) -> [Int] {
        var count = 0
        var r: SeededRandom? = rng
        var solution: [Int] = []
        search(Board(n: n, grid: [Int](repeating: 0, count: n * n))!, &count, 1, &r, &solution)
        rng = r!
        return solution
    }

    private static func search(
        _ start: Board, _ count: inout Int, _ limit: Int, _ rng: inout SeededRandom?, _ solution: inout [Int]
    ) {
        var b = start
        guard b.fillLastGaps(), b.feasible() else { return }
        // Branch on the most constrained empty cell.
        var best = -1
        var bestValues: [Int] = []
        for cell in b.g.indices where b.g[cell] == 0 {
            let values = b.candidates(cell)
            if best == -1 || values.count < bestValues.count {
                best = cell
                bestValues = values
                if values.count <= 1 { break }
            }
        }
        if best == -1 {
            count += 1
            solution = b.g
            return
        }
        rng?.shuffle(&bestValues)
        for v in bestValues {
            var next = b
            next.place(best, v)
            search(next, &count, limit, &rng, &solution)
            if count >= limit { return }
        }
    }

    /// Human-style deductions only: the last gap in a line, a cell that only one remaining
    /// number can fill (by line totals), or a number that fits only one cell. No guessing.
    static func solvableByLogic(n: Int, grid: [Int]) -> Bool {
        guard grid.count == n * n, var b = Board(n: n, grid: grid) else { return false }
        while true {
            guard b.fillLastGaps() else { return false }
            if !b.g.contains(0) { return isValidSolution(n: n, b.g) }
            guard b.feasible() else { return false }

            let empty = b.g.indices.filter { b.g[$0] == 0 }
            var options: [Int: [Int]] = [:]
            for cell in empty {
                let values = b.candidates(cell)
                if values.isEmpty { return false }
                options[cell] = values
            }
            // Naked single.
            if let cell = empty.first(where: { options[$0]?.count == 1 }), let v = options[cell]?.first {
                b.place(cell, v)
                continue
            }
            // Hidden single: a remaining number with only one possible cell.
            var forced: (cell: Int, value: Int)?
            for v in b.unused {
                let places = empty.filter { options[$0]?.contains(v) == true }
                if places.isEmpty { return false }
                if places.count == 1 {
                    forced = (places[0], v)
                    break
                }
            }
            guard let forced else { return false }
            b.place(forced.cell, forced.value)
        }
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = randomSolution(n: n, rng: &rng)

        let minGivens: Int
        let needsLogic: Bool
        switch difficulty {
        case .easy: minGivens = 2; needsLogic = true
        case .medium: minGivens = 6; needsLogic = true
        case .hard: minGivens = 0; needsLogic = false
        }

        var grid = solution
        var givens = n * n
        for i in rng.shuffled(Array(0..<(n * n))) {
            if givens <= minGivens { break }
            let saved = grid[i]
            grid[i] = 0
            let ok = needsLogic ? solvableByLogic(n: n, grid: grid) : countSolutions(n: n, grid: grid) == 1
            if ok { givens -= 1 } else { grid[i] = saved }
        }

        return Puzzle(
            kind: .magicSquare, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution
        )
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int]) -> Bool {
        guard n >= 3, s.count == n * n, Set(s) == Set(1...(n * n)) else { return false }
        let magic = constant(n)
        return lines(n).allSatisfy { line in line.reduce(0) { $0 + s[$1] } == magic }
    }

    /// Repeated numbers, full lines with the wrong total, and lines already over the total.
    static func conflicts(n: Int, _ entries: [Int?]) -> Set<Int> {
        var bad = Set<Int>()
        var seen: [Int: [Int]] = [:]
        for (i, v) in entries.enumerated() { if let v { seen[v, default: []].append(i) } }
        for cells in seen.values where cells.count > 1 { bad.formUnion(cells) }
        let magic = constant(n)
        for line in lines(n) {
            let values = line.compactMap { entries[$0] }
            let sum = values.reduce(0, +)
            if values.count == n ? sum != magic : sum > magic {
                bad.formUnion(line.filter { entries[$0] != nil })
            }
        }
        return bad
    }
}
