import Foundation

/// Water jugs (Claude-Gaspard Bachet, 1612): three jugs of known sizes and no markings. Pour
/// from one jug into another until the first is empty or the second is full; no water is
/// added or spilled. Reach the amounts shown under each jug within the move limit. Bachet's
/// own question split 8 pints into two 4s with jugs of 8, 5 and 3.
///
/// Board: a 3×3 grid. Cells 0, 1 and 2 hold the water in each jug; every other cell is given
/// 0. `Puzzle.layout`: jug sizes in cells 0…2, starting amounts in cells 3…5, the move limit in
/// cell 6. The solution holds the target amounts. A move pours from jug `from` into jug `to`.
enum WaterJugs {
    static let jugs = 3
    static let size = 3

    static func shape(for difficulty: Difficulty) -> (largest: ClosedRange<Int>, depth: Int, slack: Int) {
        switch difficulty {
        case .beginner: (6...8, 3, 3)
        case .easy: (6...8, 3, 2)
        case .medium: (8...11, 5, 1)
        case .hard: (10...14, 7, 0)
        case .expert: (12...16, 7, 0)
        }
    }

    static func capacities(_ p: Puzzle) -> [Int] { Array((p.layout ?? []).prefix(jugs)) }

    static func limit(_ p: Puzzle) -> Int {
        guard let layout = p.layout, layout.count > 2 * jugs else { return 0 }
        return layout[2 * jugs]
    }

    // MARK: Moves

    static func pour(_ water: [Int], capacities: [Int], from: Int, to: Int) -> [Int]? {
        guard from != to, water.indices.contains(from), water.indices.contains(to),
              water[from] > 0, water[to] < capacities[to] else { return nil }
        let amount = min(water[from], capacities[to] - water[to])
        var next = water
        next[from] -= amount
        next[to] += amount
        return next
    }

    private static func water(_ entries: [Int?]) -> [Int] {
        (0..<jugs).map { entries.indices.contains($0) ? entries[$0] ?? 0 : 0 }
    }

    static func result(of m: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        guard entries.count == p.cellCount,
              let next = pour(water(entries), capacities: capacities(p), from: m.from, to: m.to) else { return nil }
        var out = entries
        for i in 0..<jugs { out[i] = next[i] }
        return out
    }

    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        let w = water(entries), caps = capacities(p)
        var moves: [PuzzleMove] = []
        for from in 0..<jugs {
            for to in 0..<jugs where pour(w, capacities: caps, from: from, to: to) != nil {
                moves.append(PuzzleMove(from: from, to: to))
            }
        }
        return moves
    }

    // MARK: Search

    /// Every state reachable from `start`, with its fewest number of pours.
    static func distances(from start: [Int], capacities: [Int]) -> [[Int]: Int] {
        var dist: [[Int]: Int] = [start: 0]
        var queue = [start]
        var head = 0
        while head < queue.count {
            let s = queue[head]
            head += 1
            for from in 0..<jugs {
                for to in 0..<jugs {
                    guard let next = pour(s, capacities: capacities, from: from, to: to), dist[next] == nil else { continue }
                    dist[next] = dist[s]! + 1
                    queue.append(next)
                }
            }
        }
        return dist
    }

    /// The fewest pours from `start` to `goal`, as moves, within `budget`.
    static func fewestPours(_ start: [Int], to goal: [Int], capacities: [Int], budget: Int) -> [PuzzleMove]? {
        if start == goal { return [] }
        var seen: Set<[Int]> = [start]
        var frontier: [(state: [Int], path: [PuzzleMove])] = [(start, [])]
        for _ in 0..<max(0, budget) {
            var next: [(state: [Int], path: [PuzzleMove])] = []
            for (s, path) in frontier {
                for from in 0..<jugs {
                    for to in 0..<jugs {
                        guard let m = pour(s, capacities: capacities, from: from, to: to) else { continue }
                        let step = path + [PuzzleMove(from: from, to: to)]
                        if m == goal { return step }
                        if seen.insert(m).inserted { next.append((m, step)) }
                    }
                }
            }
            frontier = next
            if frontier.isEmpty { break }
        }
        return nil
    }

    static func solve(_ p: Puzzle, entries: [Int?], budget: Int) -> [PuzzleMove]? {
        guard entries.count == p.cellCount, p.solution.count >= jugs else { return nil }
        return fewestPours(water(entries), to: Array(p.solution.prefix(jugs)), capacities: capacities(p), budget: budget)
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (largest, depth, slack) = shape(for: difficulty)
        while true {
            let big = largest.lowerBound + rng.int(below: largest.count)
            let middle = 2 + rng.int(below: big - 2)          // 2 … big - 1
            guard middle >= 3 else { continue }
            let small = 1 + rng.int(below: middle - 1)        // 1 … middle - 1
            let caps = [big, middle, small]
            let start = [big, 0, 0]
            let dist = distances(from: start, capacities: caps)
            // Targets far enough away; the farthest ones make the hardest puzzles.
            let far = dist.filter { $0.value >= depth }.sorted { a, b in
                a.value != b.value ? a.value > b.value : a.key.lexicographicallyPrecedes(b.key)
            }
            guard !far.isEmpty else { continue }
            let pick = far[rng.int(below: min(far.count, 4))]
            var layout = [Int](repeating: -1, count: size * size)
            var givens = [Int?](repeating: 0, count: size * size)
            var solution = [Int](repeating: 0, count: size * size)
            for i in 0..<jugs {
                layout[i] = caps[i]
                layout[jugs + i] = start[i]
                givens[i] = nil
                solution[i] = pick.key[i]
            }
            layout[2 * jugs] = pick.value + slack
            return Puzzle(kind: .waterJugs, difficulty: difficulty, seed: seed, size: size,
                          givens: givens, solution: solution, layout: layout)
        }
    }

    // MARK: Validation

    static func startEntries(_ p: Puzzle) -> [Int?] {
        let layout = p.layout ?? []
        return (0..<p.cellCount).map { i in
            if let given = p.givens[i] { return given }
            return i < jugs && layout.count > jugs + i ? max(0, layout[jugs + i]) : 0
        }
    }

    static func isWellFormed(_ p: Puzzle) -> Bool {
        guard p.size == size, let layout = p.layout, layout.count == size * size, limit(p) > 0 else { return false }
        let caps = capacities(p)
        let start = Array(layout[jugs..<(2 * jugs)])
        let goal = Array(p.solution.prefix(jugs))
        guard caps.allSatisfy({ $0 > 0 }), (0..<jugs).allSatisfy({ start[$0] >= 0 && start[$0] <= caps[$0] && goal[$0] >= 0 && goal[$0] <= caps[$0] }),
              start.reduce(0, +) == goal.reduce(0, +) else { return false }
        for i in jugs..<(size * size) where p.givens[i] != 0 || p.solution[i] != 0 { return false }
        return (0..<jugs).allSatisfy { p.givens[$0] == nil }
    }

    static func isSolvable(_ p: Puzzle) -> Bool {
        solve(p, entries: startEntries(p), budget: limit(p)) != nil
    }
}
