import Foundation

/// Nonogram (Picross): reveal a picture from run-length clues.
/// Internally `-1` is unknown, `0` empty, `1` filled.
enum Nonogram {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 5
        case .medium: 8
        case .hard: 10
        case .expert: 12
        }
    }

    static func clue(for line: [Int]) -> [Int] {
        var runs: [Int] = []
        var run = 0
        for v in line {
            if v == 1 { run += 1 } else if run > 0 { runs.append(run); run = 0 }
        }
        if run > 0 { runs.append(run) }
        return runs
    }

    static func clues(_ s: [Int], n: Int) -> (rows: [[Int]], cols: [[Int]]) {
        let rows = (0..<n).map { r in clue(for: (0..<n).map { s[r * n + $0] }) }
        let cols = (0..<n).map { c in clue(for: (0..<n).map { s[$0 * n + c] }) }
        return (rows, cols)
    }

    // MARK: Line solver

    /// Returns the line with every cell that is forced across all placements
    /// consistent with `line`, or nil if no placement fits.
    static func solveLine(_ clue: [Int], _ line: [Int]) -> [Int]? {
        let n = line.count
        var canFill = [Bool](repeating: false, count: n)
        var canEmpty = [Bool](repeating: false, count: n)
        var found = false
        var work = [Int](repeating: 0, count: n)

        // Suffix minimum lengths so we prune placements that cannot fit.
        var minRemaining = [Int](repeating: 0, count: clue.count + 1)
        for k in stride(from: clue.count - 1, through: 0, by: -1) {
            minRemaining[k] = clue[k] + minRemaining[k + 1] + (k + 1 < clue.count ? 1 : 0)
        }

        func place(_ k: Int, _ pos: Int) {
            if k == clue.count {
                for i in pos..<n where line[i] == 1 { return }
                for i in pos..<n { work[i] = 0 }
                found = true
                for i in 0..<n { if work[i] == 1 { canFill[i] = true } else { canEmpty[i] = true } }
                return
            }
            let len = clue[k]
            var start = pos
            while start + minRemaining[k] <= n {
                // Cells pos..<start are empty.
                if start > pos, line[start - 1] == 1 { return }
                var fits = true
                for i in start..<(start + len) where line[i] == 0 { fits = false; break }
                let end = start + len
                if fits, end < n, line[end] == 1 { fits = false }
                if fits {
                    for i in pos..<start { work[i] = 0 }
                    for i in start..<end { work[i] = 1 }
                    if end < n {
                        work[end] = 0
                        place(k + 1, end + 1)
                    } else {
                        place(k + 1, end)
                    }
                }
                start += 1
            }
        }
        place(0, 0)
        guard found else { return nil }
        var result = line
        for i in 0..<n {
            if canFill[i] && !canEmpty[i] { result[i] = 1 } else if canEmpty[i] && !canFill[i] { result[i] = 0 }
        }
        return result
    }

    /// Repeatedly applies the line solver to every row and column.
    /// Returns false on contradiction.
    static func propagate(_ g: inout [Int], n: Int, rows: [[Int]], cols: [[Int]]) -> Bool {
        var dirtyRows = Set(0..<n), dirtyCols = Set(0..<n)
        while !dirtyRows.isEmpty || !dirtyCols.isEmpty {
            for r in dirtyRows.sorted() {
                let idx = (0..<n).map { r * n + $0 }
                guard let solved = solveLine(rows[r], idx.map { g[$0] }) else { return false }
                for (k, i) in idx.enumerated() where g[i] != solved[k] { g[i] = solved[k]; dirtyCols.insert(k) }
            }
            dirtyRows.removeAll()
            for c in dirtyCols.sorted() {
                let idx = (0..<n).map { $0 * n + c }
                guard let solved = solveLine(cols[c], idx.map { g[$0] }) else { return false }
                for (k, i) in idx.enumerated() where g[i] != solved[k] { g[i] = solved[k]; dirtyRows.insert(k) }
            }
            dirtyCols.removeAll()
        }
        return true
    }

    // MARK: Solver

    static func countSolutions(n: Int, rows: [[Int]], cols: [[Int]], limit: Int = 2) -> Int {
        var count = 0
        search([Int](repeating: -1, count: n * n), n: n, rows: rows, cols: cols, &count, limit)
        return count
    }

    private static func search(_ grid: [Int], n: Int, rows: [[Int]], cols: [[Int]], _ count: inout Int, _ limit: Int) {
        var g = grid
        guard propagate(&g, n: n, rows: rows, cols: cols) else { return }
        guard let cell = g.firstIndex(of: -1) else { count += 1; return }
        for v in [1, 0] {
            g[cell] = v
            search(g, n: n, rows: rows, cols: cols, &count, limit)
            if count >= limit { return }
        }
    }

    static func solvableByLineLogic(n: Int, rows: [[Int]], cols: [[Int]]) -> Bool {
        var g = [Int](repeating: -1, count: n * n)
        return propagate(&g, n: n, rows: rows, cols: cols) && !g.contains(-1)
    }

    // MARK: Generation

    /// Random noise smoothed by a majority filter, so the result reads as shapes
    /// rather than static, then accepted only if the clues pin down one picture.
    static func generate(difficulty: Difficulty, seed: UInt64, attemptLimit: Int = 400) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let needsLineLogic = difficulty < .hard

        for _ in 0..<max(0, attemptLimit) {
            let density = 0.5 + rng.unit() * 0.15
            var s = (0..<(n * n)).map { _ in rng.unit() < density ? 1 : 0 }
            if n > 5 { s = smooth(s, n: n) }
            let filled = s.reduce(0, +)
            guard filled > n * n / 4, filled < n * n * 4 / 5 else { continue }
            let (rows, cols) = clues(s, n: n)
            let ok = needsLineLogic
                ? solvableByLineLogic(n: n, rows: rows, cols: cols)
                : countSolutions(n: n, rows: rows, cols: cols) == 1
            if ok {
                return Puzzle(
                    kind: .nonogram, difficulty: difficulty, seed: seed, size: n,
                    givens: Array(repeating: nil, count: n * n), solution: s,
                    rowClues: rows, columnClues: cols
                )
            }
        }
        // A finite search must never weaken the difficulty guarantee. Build a
        // deterministic one-run silhouette with a full edge column instead.
        // That column anchors every row's single run, so line logic alone
        // reconstructs the entire picture. Reflections/transpose preserve this.
        let solution = fallbackSilhouette(n: n, rng: &rng)
        let (rows, cols) = clues(solution, n: n)
        return Puzzle(
            kind: .nonogram, difficulty: difficulty, seed: seed, size: n,
            givens: Array(repeating: nil, count: n * n), solution: solution,
            rowClues: rows, columnClues: cols
        )
    }

    private static func fallbackSilhouette(n: Int, rng: inout SeededRandom) -> [Int] {
        // 1/3 to 2/3-width runs with one full row guarantee a useful density.
        let low = max(1, n / 3)
        let high = max(low, n * 2 / 3)
        var lengths = (0..<(n - 1)).map { _ in low + rng.int(below: high - low + 1) }
        lengths.append(n)
        lengths.sort(by: >)
        let flipRows = rng.int(below: 2) == 1
        let flipCols = rng.int(below: 2) == 1
        let transpose = rng.int(below: 2) == 1
        return (0..<(n * n)).map { i in
            let r = transpose ? i % n : i / n
            let c = transpose ? i / n : i % n
            return (flipCols ? n - 1 - c : c) < lengths[flipRows ? n - 1 - r : r] ? 1 : 0
        }
    }

    private static func smooth(_ s: [Int], n: Int) -> [Int] {
        var out = s
        for r in 0..<n {
            for c in 0..<n {
                var total = 0, cells = 0
                for dr in -1...1 {
                    for dc in -1...1 {
                        let rr = r + dr, cc = c + dc
                        guard rr >= 0, rr < n, cc >= 0, cc < n else { continue }
                        cells += 1; total += s[rr * n + cc]
                    }
                }
                out[r * n + c] = total * 2 > cells ? 1 : (total * 2 == cells ? s[r * n + c] : 0)
            }
        }
        return out
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int], rows: [[Int]], cols: [[Int]]) -> Bool {
        guard s.count == n * n else { return false }
        let (r, c) = clues(s, n: n)
        return r == rows && c == cols
    }

    /// Lines whose filled runs can no longer match their clue.
    static func conflicts(n: Int, _ entries: [Int?], rows: [[Int]], cols: [[Int]]) -> Set<Int> {
        var bad = Set<Int>()
        for r in 0..<n {
            let idx = (0..<n).map { r * n + $0 }
            if solveLine(rows[r], idx.map { entries[$0] ?? -1 }) == nil { bad.formUnion(idx) }
        }
        for c in 0..<n {
            let idx = (0..<n).map { $0 * n + c }
            if solveLine(cols[c], idx.map { entries[$0] ?? -1 }) == nil { bad.formUnion(idx) }
        }
        return bad
    }
}
