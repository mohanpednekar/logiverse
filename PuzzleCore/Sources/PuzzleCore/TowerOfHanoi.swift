import Foundation

/// The Tower of Hanoi (Édouard Lucas, 1883): discs of different sizes sit on three pegs. Move
/// one disc at a time, always the top disc of a peg, and never onto a smaller disc. Here the
/// discs start scattered over the pegs, and every disc must end on the ringed peg within the
/// move limit.
///
/// Board: an n×n grid with n = number of discs. Cell i (i < n) holds the peg (0, 1 or 2) of
/// disc i, the smallest disc first; every other cell is given 0. `Puzzle.layout` holds the
/// starting peg of each disc in cells 0…n-1, the move limit in cell n and the target peg in cell
/// n + 1. The solution has every disc on the target peg. A move goes from peg `from` to peg `to`.
enum TowerOfHanoi {
    static let pegs = 3

    static func shape(for difficulty: Difficulty) -> (discs: Int, slack: Int) {
        switch difficulty {
        case .beginner: (3, 3)
        case .easy: (4, 2)
        case .medium: (5, 1)
        case .hard: (6, 0)
        case .expert: (7, 0)
        }
    }

    static func discs(_ p: Puzzle) -> Int { p.size }

    static func limit(_ p: Puzzle) -> Int {
        guard let layout = p.layout, layout.count > p.size else { return 0 }
        return layout[p.size]
    }

    static func target(_ p: Puzzle) -> Int {
        guard let layout = p.layout, layout.count > p.size + 1 else { return 0 }
        return layout[p.size + 1]
    }

    // MARK: Moves

    /// The smallest disc on `peg`, if any.
    static func top(_ state: [Int], peg: Int) -> Int? { state.firstIndex(of: peg) }

    /// The discs' pegs after moving the top disc of `from` onto `to`, or nil if not allowed.
    static func move(_ state: [Int], from: Int, to: Int) -> [Int]? {
        guard from != to, (0..<pegs).contains(from), (0..<pegs).contains(to),
              let disc = top(state, peg: from) else { return nil }
        if let onto = top(state, peg: to), onto < disc { return nil }
        var next = state
        next[disc] = to
        return next
    }

    private static func discState(_ entries: [Int?], count: Int) -> [Int] {
        (0..<count).map { entries.indices.contains($0) ? entries[$0] ?? 0 : 0 }
    }

    static func result(of m: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        let n = discs(p)
        guard entries.count == p.cellCount, let next = move(discState(entries, count: n), from: m.from, to: m.to) else { return nil }
        var out = entries
        for i in 0..<n { out[i] = next[i] }
        return out
    }

    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        let state = discState(entries, count: discs(p))
        var moves: [PuzzleMove] = []
        for from in 0..<pegs {
            for to in 0..<pegs where move(state, from: from, to: to) != nil { moves.append(PuzzleMove(from: from, to: to)) }
        }
        return moves
    }

    // MARK: Search

    private static func key(_ state: [Int]) -> Int { state.reversed().reduce(0) { $0 * pegs + $1 } }

    /// The fewest moves from `state` to every disc on `target`, as (from, to) pairs, within
    /// `budget`.
    static func fewestMoves(_ state: [Int], target: Int, budget: Int) -> [PuzzleMove]? {
        if (8...9).contains(state.count) { return ExtendedHanoi.solve(state, target: target, budget: budget) }
        if state.allSatisfy({ $0 == target }) { return [] }
        var seen: Set<Int> = [key(state)]
        var frontier: [(state: [Int], path: [PuzzleMove])] = [(state, [])]
        for _ in 0..<max(0, budget) {
            var next: [(state: [Int], path: [PuzzleMove])] = []
            for (s, path) in frontier {
                for from in 0..<pegs {
                    for to in 0..<pegs {
                        guard let m = move(s, from: from, to: to) else { continue }
                        let step = path + [PuzzleMove(from: from, to: to)]
                        if m.allSatisfy({ $0 == target }) { return step }
                        if seen.insert(key(m)).inserted { next.append((m, step)) }
                    }
                }
            }
            frontier = next
            if frontier.isEmpty { break }
        }
        return nil
    }

    static func solve(_ p: Puzzle, entries: [Int?], budget: Int) -> [PuzzleMove]? {
        guard entries.count == p.cellCount else { return nil }
        return fewestMoves(discState(entries, count: discs(p)), target: target(p), budget: budget)
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (n, slack) = shape(for: difficulty)
        let goal = rng.int(below: pegs)
        while true {
            let start = (0..<n).map { _ in rng.int(below: pegs) }
            // Any arrangement can be finished in at most 2ⁿ - 1 moves.
            guard let best = fewestMoves(start, target: goal, budget: 1 << n),
                  best.count >= (1 << (n - 1)) else { continue }
            var layout = [Int](repeating: -1, count: n * n)
            var givens = [Int?](repeating: 0, count: n * n)
            var solution = [Int](repeating: 0, count: n * n)
            for i in 0..<n {
                layout[i] = start[i]
                givens[i] = nil
                solution[i] = goal
            }
            layout[n] = best.count + slack
            layout[n + 1] = goal
            return Puzzle(kind: .towerOfHanoi, difficulty: difficulty, seed: seed, size: n,
                          givens: givens, solution: solution, layout: layout)
        }
    }

    // MARK: Validation

    static func startEntries(_ p: Puzzle) -> [Int?] {
        let layout = p.layout ?? []
        return (0..<p.cellCount).map { i in
            if let given = p.givens[i] { return given }
            return layout.indices.contains(i) ? max(0, layout[i]) : 0
        }
    }

    static func isWellFormed(_ p: Puzzle) -> Bool {
        let n = p.size
        guard n >= 2, n * n >= n + 2, let layout = p.layout, layout.count == n * n,
              (0..<pegs).contains(target(p)), limit(p) > 0 else { return false }
        for i in 0..<(n * n) {
            if i < n {
                guard p.givens[i] == nil, (0..<pegs).contains(layout[i]), p.solution[i] == target(p) else { return false }
            } else if p.givens[i] != 0 || p.solution[i] != 0 {
                return false
            }
        }
        return true
    }

    static func isSolvable(_ p: Puzzle) -> Bool {
        solve(p, entries: startEntries(p), budget: limit(p)) != nil
    }
}
