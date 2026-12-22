import Foundation

/// The knight's tour, as a numbering puzzle: a knight visits every square of an n×n board once,
/// and the squares are numbered 1, 2, 3, … in the order it lands on them. Some numbers are
/// given; fill in the rest so that each number is a knight's move from the one before.
///
/// The tour is open (the last square needn't be a knight's move from the first). The oldest
/// known knight's path is in Sanskrit verse: Rudrata's Kavyalankara (9th century) arranges a
/// poem so that its syllables, read in a knight's order over half a board, still make sense.
///
/// Values are 1…n²; `0` marks an empty square in solver grids.
enum KnightsTour {
    static func size(for difficulty: Difficulty) -> Int {
        difficulty <= .easy ? 5 : 6
    }

    /// Hard boards stop taking numbers away at this many, so proving them unique stays quick.
    static let fewestGivens = 8
    /// Expert boards go further.
    static let fewestExpertGivens = 6
    /// Search steps allowed when proving an Expert board unique below `fewestGivens`.
    static let expertSearchBudget = 200_000

    // MARK: Board

    /// For each square, the squares a knight's move away.
    static func moves(_ n: Int) -> [[Int]] {
        (0..<(n * n)).map { i in
            let r = i / n, c = i % n
            return [(1, 2), (2, 1), (-1, 2), (-2, 1), (1, -2), (2, -1), (-1, -2), (-2, -1)].compactMap { dr, dc in
                let r2 = r + dr, c2 = c + dc
                return (0..<n).contains(r2) && (0..<n).contains(c2) ? r2 * n + c2 : nil
            }
        }
    }

    static func isKnightMove(_ a: Int, _ b: Int, n: Int) -> Bool {
        let dr = abs(a / n - b / n), dc = abs(a % n - b % n)
        return (dr == 1 && dc == 2) || (dr == 2 && dc == 1)
    }

    /// Fewest knight's moves between every pair of squares.
    static func distances(_ n: Int, moves: [[Int]]) -> [[Int]] {
        (0..<(n * n)).map { start in
            var d = [Int](repeating: -1, count: n * n)
            d[start] = 0
            var queue = [start]
            var head = 0
            while head < queue.count {
                let x = queue[head]
                head += 1
                for y in moves[x] where d[y] < 0 {
                    d[y] = d[x] + 1
                    queue.append(y)
                }
            }
            return d
        }
    }

    /// Whether a knight can get from `a` to `b` in exactly `steps` moves (as far as distance and
    /// square colour can tell: each move changes colour).
    static func reachable(_ a: Int, _ b: Int, in steps: Int, distances: [[Int]]) -> Bool {
        let d = distances[a][b]
        return d >= 0 && d <= steps && (steps - d) % 2 == 0
    }

    // MARK: Tours

    /// A random open tour, as the squares in visiting order. Warnsdorff's rule (go where fewest
    /// onward moves remain) with random tie-breaks, backtracking within a budget; a start square
    /// that leads nowhere is swapped for another.
    static func randomTour(n: Int, rng: inout SeededRandom) -> [Int] {
        let m = moves(n)
        while true {
            let start = rng.int(below: n * n)
            var path = [start]
            var used = [Bool](repeating: false, count: n * n)
            used[start] = true
            var budget = 20_000
            if extend(&path, &used, m, &budget, &rng) { return path }
        }
    }

    private static func extend(_ path: inout [Int], _ used: inout [Bool], _ m: [[Int]], _ budget: inout Int,
                               _ rng: inout SeededRandom) -> Bool {
        budget -= 1
        if budget < 0 { return false }
        if path.count == used.count { return true }
        let free = used
        var next = m[path.last!].filter { !free[$0] }
        rng.shuffle(&next)
        let onward = next.map { y in m[y].filter { !free[$0] }.count }
        next = next.indices.sorted { a, b in
            onward[a] != onward[b] ? onward[a] < onward[b] : a < b
        }.map { next[$0] }
        for y in next {
            path.append(y)
            used[y] = true
            if extend(&path, &used, m, &budget, &rng) { return true }
            path.removeLast()
            used[y] = false
        }
        return false
    }

    // MARK: Solver

    /// Counts the tours that agree with `grid` (square → number, 0 = empty), up to `limit`.
    /// After `budget` search steps it gives up and returns `limit`, so a hard proof counts as
    /// "not unique". The step count, not the clock, keeps the answer the same on every device.
    static func countSolutions(n: Int, grid: [Int], limit: Int = 2, budget: Int = .max) -> Int {
        let total = n * n
        var square = [Int](repeating: -1, count: total + 1) // number → square
        for (i, v) in grid.enumerated() where v > 0 {
            guard v <= total, square[v] < 0 else { return 0 }
            square[v] = i
        }
        let m = moves(n)
        let d = distances(n, moves: m)
        // The next given number after each number.
        var nextGiven = [Int](repeating: 0, count: total + 2)
        var upcoming = 0
        for k in stride(from: total, through: 1, by: -1) {
            nextGiven[k] = upcoming
            if square[k] >= 0 { upcoming = k }
        }
        var used = grid.map { $0 > 0 }
        var count = 0
        var steps = 0
        func place(_ k: Int, after previous: Int) {
            if count >= limit { return }
            steps += 1
            if steps > budget {
                count = limit
                return
            }
            if k > total {
                count += 1
                return
            }
            if square[k] >= 0 {
                if previous < 0 || isKnightMove(previous, square[k], n: n) { place(k + 1, after: square[k]) }
                return
            }
            let target = nextGiven[k]
            let options = previous < 0 ? Array(0..<total) : m[previous]
            for c in options where !used[c] {
                if target > 0 && !reachable(c, square[target], in: target - k, distances: d) { continue }
                used[c] = true
                square[k] = c
                place(k + 1, after: c)
                square[k] = -1
                used[c] = false
                if count >= limit { return }
            }
        }
        place(1, after: -1)
        return count
    }

    /// The squares each missing number can still take, judged from the nearest numbers placed
    /// below and above it. `grid` is square → number (0 = empty).
    static func candidates(n: Int, grid: [Int], distances d: [[Int]]) -> [Int: [Int]] {
        let total = n * n
        var square = [Int](repeating: -1, count: total + 1)
        for (i, v) in grid.enumerated() where v > 0 && v <= total { square[v] = i }
        var result: [Int: [Int]] = [:]
        var below = 0
        for k in 1...total {
            if square[k] >= 0 {
                below = k
                continue
            }
            var above = 0
            for j in (k + 1)...max(k + 1, total) where j <= total && square[j] >= 0 {
                above = j
                break
            }
            result[k] = (0..<total).filter { c in
                grid[c] == 0
                    && (below == 0 || reachable(square[below], c, in: k - below, distances: d))
                    && (above == 0 || reachable(c, square[above], in: above - k, distances: d))
            }
        }
        return result
    }

    /// True when "a number with one square left" and "a square only one number can reach"
    /// alone fill the board.
    static func solvableByLogic(n: Int, grid start: [Int]) -> Bool {
        let total = n * n
        let d = distances(n, moves: moves(n))
        var grid = start
        while grid.contains(0) {
            let options = candidates(n: n, grid: grid, distances: d)
            if options.values.contains(where: \.isEmpty) { return false }
            if let single = options.first(where: { $0.value.count == 1 }) {
                grid[single.value[0]] = single.key
                continue
            }
            var reachedBy = [Int: [Int]]()
            for (k, squares) in options { for c in squares { reachedBy[c, default: []].append(k) } }
            if (0..<total).contains(where: { grid[$0] == 0 && reachedBy[$0] == nil }) { return false }
            guard let only = reachedBy.first(where: { $0.value.count == 1 }) else { return false }
            grid[only.key] = only.value[0]
        }
        return isValidSolution(n: n, grid)
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let tour = randomTour(n: n, rng: &rng)
        var solution = [Int](repeating: 0, count: n * n)
        for (k, square) in tour.enumerated() { solution[square] = k + 1 }

        var grid = solution
        var givens = n * n
        for square in rng.shuffled(Array(0..<(n * n))) {
            if difficulty >= .hard && givens <= (difficulty == .expert ? fewestExpertGivens : fewestGivens) { break }
            let saved = grid[square]
            grid[square] = 0
            // Expert's extra clue removals get a search budget, so a slow proof keeps the clue
            // instead of leaving the player on the loading screen.
            let budget = givens <= fewestGivens ? expertSearchBudget : .max
            let ok = difficulty >= .hard
                ? countSolutions(n: n, grid: grid, budget: budget) == 1
                : solvableByLogic(n: n, grid: grid)
            if ok { givens -= 1 } else { grid[square] = saved }
        }
        return Puzzle(
            kind: .knightsTour, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution
        )
    }

    // MARK: Rules

    static func isValidSolution(n: Int, _ s: [Int]) -> Bool {
        let total = n * n
        guard s.count == total, Set(s) == Set(1...total) else { return false }
        var square = [Int](repeating: 0, count: total + 1)
        for (i, v) in s.enumerated() { square[v] = i }
        return (1..<total).allSatisfy { isKnightMove(square[$0], square[$0 + 1], n: n) }
    }

    /// Repeated numbers, and consecutive numbers that aren't a knight's move apart.
    static func conflicts(n: Int, _ entries: [Int?]) -> Set<Int> {
        var bad = Set<Int>()
        var at: [Int: [Int]] = [:]
        for (i, v) in entries.enumerated() { if let v { at[v, default: []].append(i) } }
        for (_, squares) in at where squares.count > 1 { bad.formUnion(squares) }
        for (v, squares) in at {
            guard let next = at[v + 1] else { continue }
            for a in squares { for b in next where !isKnightMove(a, b, n: n) { bad.formUnion([a, b]) } }
        }
        return bad
    }
}
