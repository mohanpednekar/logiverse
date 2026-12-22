import Foundation

/// The eight queens problem (Max Bezzel, 1848), on an N×N board: place N queens so that no two
/// share a row, a column or a diagonal. Some queens are given, and the rest have exactly one
/// place each.
///
/// Values: 1 is a queen and 0 is a square without one (a square the player has crossed out).
/// Givens are queens only. The solution has a 1 on every queen's square and 0 elsewhere.
enum Queens {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner: 5
        case .easy: 6
        case .medium: 7
        case .hard: 8
        case .expert: 10
        }
    }

    /// Whether queens on squares `a` and `b` attack each other.
    static func attacks(_ a: Int, _ b: Int, n: Int) -> Bool {
        guard a != b else { return false }
        let ra = a / n, ca = a % n, rb = b / n, cb = b % n
        return ra == rb || ca == cb || abs(ra - rb) == abs(ca - cb)
    }

    // MARK: Solver

    /// Every solution that keeps the queens already on `grid` (1 = queen), up to `limit`.
    /// Each solution is a list of columns, one per row.
    static func solutions(n: Int, grid: [Int], limit: Int = .max) -> [[Int]] {
        var fixed = [Int](repeating: -1, count: n)
        for i in 0..<(n * n) where grid[i] == 1 {
            // Two given queens in one row can't both stand.
            guard fixed[i / n] == -1 else { return [] }
            fixed[i / n] = i % n
        }
        var found: [[Int]] = []
        var cols = [Int](repeating: -1, count: n)
        func safe(_ r: Int, _ c: Int) -> Bool {
            for r2 in 0..<n where r2 != r && cols[r2] >= 0 {
                if cols[r2] == c || abs(cols[r2] - c) == abs(r2 - r) { return false }
            }
            return true
        }
        // Place the given queens first; a clash among them means no solution.
        for r in 0..<n where fixed[r] >= 0 {
            guard safe(r, fixed[r]) else { return [] }
            cols[r] = fixed[r]
        }
        func place(_ r: Int) {
            if found.count >= limit { return }
            if r == n {
                found.append(cols)
                return
            }
            if fixed[r] >= 0 {
                place(r + 1)
                return
            }
            for c in 0..<n where safe(r, c) {
                cols[r] = c
                place(r + 1)
                cols[r] = -1
                if found.count >= limit { return }
            }
        }
        place(0)
        return found
    }

    static func countSolutions(n: Int, grid: [Int], limit: Int = 2) -> Int {
        solutions(n: n, grid: grid, limit: limit).count
    }

    // MARK: Logic

    /// The squares still open for a queen: no queen there yet and none attacking it.
    static func openSquares(n: Int, grid: [Int]) -> Set<Int> {
        let queens = (0..<(n * n)).filter { grid[$0] == 1 }
        return Set((0..<(n * n)).filter { i in grid[i] != 1 && !queens.contains { attacks($0, i, n: n) } })
    }

    /// The rows, then the columns, as square lists.
    static func lines(_ n: Int) -> [[Int]] {
        (0..<n).map { r in (0..<n).map { r * n + $0 } } + (0..<n).map { c in (0..<n).map { $0 * n + c } }
    }

    enum Deduction: Equatable {
        /// A row or column (index into `lines`) has one open square left, so the queen goes there.
        case lastSquare(line: Int, square: Int)
        /// A queen on `square` would leave the row or column `line` with nowhere to go.
        case wouldBlock(square: Int, line: Int)
    }

    /// The easiest deduction from this position, or nil if none applies (or a line already
    /// has no room, which means a mistake). `grid` holds 1 for queens and anything else for
    /// squares without one; `ruledOut` are squares known to hold no queen (crosses that
    /// aren't mistakes).
    static func nextDeduction(n: Int, grid: [Int], ruledOut: Set<Int> = []) -> Deduction? {
        let open = openSquares(n: n, grid: grid).subtracting(ruledOut)
        let all = lines(n)
        let needy = all.indices.filter { k in !all[k].contains { grid[$0] == 1 } }
        for k in needy {
            let room = all[k].filter { open.contains($0) }
            if room.count == 1 { return .lastSquare(line: k, square: room[0]) }
        }
        for square in open.sorted() {
            for k in needy where !all[k].contains(square) {
                if !all[k].contains(where: { open.contains($0) && !attacks(square, $0, n: n) }) {
                    return .wouldBlock(square: square, line: k)
                }
            }
        }
        return nil
    }

    /// True when last squares and "a queen here would block a line" alone place every queen.
    static func solvableByLogic(n: Int, grid: [Int]) -> Bool {
        var g = grid.map { $0 == 1 ? 1 : 0 }
        var ruledOut = Set<Int>()
        while g.filter({ $0 == 1 }).count < n {
            // Squares ruled out earlier are as good as attacked.
            let open = openSquares(n: n, grid: g).subtracting(ruledOut)
            let all = lines(n)
            let needy = all.indices.filter { k in !all[k].contains { g[$0] == 1 } }
            if needy.contains(where: { k in !all[k].contains { open.contains($0) } }) { return false }
            if let k = needy.first(where: { k in all[k].filter { open.contains($0) }.count == 1 }),
               let square = all[k].first(where: { open.contains($0) }) {
                g[square] = 1
                continue
            }
            var progressed = false
            for square in open.sorted() {
                let blocks = needy.contains { k in
                    !all[k].contains(square) && !all[k].contains { open.contains($0) && !attacks(square, $0, n: n) }
                }
                if blocks {
                    ruledOut.insert(square)
                    progressed = true
                }
            }
            if !progressed { return false }
        }
        return isValidSolution(n: n, g)
    }

    // MARK: Generation

    /// `size` overrides the difficulty's board size (the Watch uses 5×5); leaving it out keeps
    /// every existing seed's board exactly as it was.
    static func generate(difficulty: Difficulty, seed: UInt64, size: Int? = nil) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size ?? self.size(for: difficulty)
        let all = solutions(n: n, grid: [Int](repeating: 0, count: n * n))
        let cols = all[rng.int(below: all.count)]
        var solution = [Int](repeating: 0, count: n * n)
        for r in 0..<n { solution[r * n + cols[r]] = 1 }

        // Take queens away while the rest still decide the board: by logic alone for easy and
        // medium, by a unique answer for hard and expert. Easy keeps one more queen than it needs.
        var grid = solution
        let queens = rng.shuffled((0..<(n * n)).filter { solution[$0] == 1 })
        var removed: [Int] = []
        for square in queens {
            grid[square] = 0
            let ok = difficulty >= .hard ? countSolutions(n: n, grid: grid) == 1 : solvableByLogic(n: n, grid: grid)
            if ok { removed.append(square) } else { grid[square] = 1 }
        }
        if difficulty <= .easy, let back = removed.last { grid[back] = 1 }

        return Puzzle(
            kind: .queens, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == 1 ? 1 : nil }, solution: solution
        )
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int]) -> Bool {
        guard s.count == n * n, s.allSatisfy({ $0 == 0 || $0 == 1 }) else { return false }
        let queens = (0..<(n * n)).filter { s[$0] == 1 }
        guard queens.count == n else { return false }
        for (k, a) in queens.enumerated() {
            for b in queens[(k + 1)...] where attacks(a, b, n: n) { return false }
        }
        return true
    }

    /// Queens that attack another queen. Crosses never conflict: they are the player's notes.
    static func conflicts(n: Int, _ entries: [Int?]) -> Set<Int> {
        let queens = (0..<(n * n)).filter { entries[$0] == 1 }
        var bad = Set<Int>()
        for (k, a) in queens.enumerated() {
            for b in queens[(k + 1)...] where attacks(a, b, n: n) {
                bad.insert(a)
                bad.insert(b)
            }
        }
        return bad
    }

    /// Rows and columns (indices into `lines`) that hold exactly one queen, none of them under attack.
    static func completedLines(n: Int, _ entries: [Int?]) -> Set<Int> {
        let bad = conflicts(n: n, entries)
        var done = Set<Int>()
        for (k, line) in lines(n).enumerated() {
            let queens = line.filter { entries[$0] == 1 }
            if queens.count == 1, !bad.contains(queens[0]) { done.insert(k) }
        }
        return done
    }
}
