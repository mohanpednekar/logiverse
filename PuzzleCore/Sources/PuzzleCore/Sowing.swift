import Foundation

/// Sowing, a solitaire puzzle on the mancala idea: pits sit in a ring around the board, one of
/// them the store. Tap a pit to lift all its seeds and drop them one by one clockwise into the
/// following pits (the store included). If the last seed lands in a pit that already had
/// seeds, lift those too and keep sowing. The sowing stops when the last seed lands in the
/// store or in an empty pit. Goal: every seed in the store within the move limit.
///
/// Every sowing moves seeds forward, and each lap of the ring drops one into the store, so any
/// position can be finished eventually. The puzzle is doing it in few enough sowings. The
/// generator finds the fewest by breadth-first search and sets the limit from it, so a
/// solution within the limit always exists; the validator searches again to prove it.
///
/// The ring runs clockwise around the edge of an n×n grid from the top-left cell, which is the
/// store. `Puzzle.layout`: seeds in each pit at the start, -1 for cells inside the ring, and the
/// move limit in the store's cell. Cells inside the ring are given as 0. Entries are seed
/// counts. The solution has every seed in the store.
enum Sowing {
    static func shape(for difficulty: Difficulty) -> (n: Int, seeds: Int, slack: Int) {
        switch difficulty {
        case .beginner: (3, 5, 4)
        case .easy: (3, 5, 3)
        case .medium: (4, 7, 2)
        case .hard: (4, 9, 1)
        case .expert: (4, 10, 0)
        }
    }

    /// Seeds in a ring of at most 15 pits are packed four bits a pit, so a board holds at most
    /// 15 seeds.
    static let maxSeeds = 15

    /// The ring's cells in sowing order; the first is the store.
    static func ring(_ n: Int) -> [Int] {
        guard n >= 2 else { return [] }
        var cells: [Int] = []
        for c in 0..<n { cells.append(c) }
        for r in 1..<n { cells.append(r * n + n - 1) }
        for c in stride(from: n - 2, through: 0, by: -1) { cells.append((n - 1) * n + c) }
        for r in stride(from: n - 2, through: 1, by: -1) { cells.append(r * n) }
        return cells
    }

    static let store = 0

    static func limit(_ p: Puzzle) -> Int {
        guard let layout = p.layout, !layout.isEmpty else { return 0 }
        return layout[store]
    }

    // MARK: Sowing

    /// Sows the pit at ring position `start` (seed counts in ring order). Returns nil if the pit
    /// is empty or is the store.
    static func sow(_ seeds: [Int], from start: Int) -> [Int]? {
        let length = seeds.count
        guard start > 0, start < length, seeds[start] > 0 else { return nil }
        var s = seeds
        var pit = start
        while true {
            var hand = s[pit]
            s[pit] = 0
            var at = pit
            while hand > 0 {
                at = (at + 1) % length
                s[at] += 1
                hand -= 1
            }
            // Ends in the store or an empty pit; otherwise lift the pit and carry on. Each lap
            // drops a seed in the store, so this always ends.
            if at == store || s[at] == 1 { return s }
            pit = at
        }
    }

    private static func ringSeeds(_ entries: [Int?], n: Int) -> [Int] {
        ring(n).map { entries.indices.contains($0) ? entries[$0] ?? 0 : 0 }
    }

    static func result(of move: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        let cells = ring(p.size)
        guard entries.count == p.cellCount, let start = cells.firstIndex(of: move.from),
              let sown = sow(ringSeeds(entries, n: p.size), from: start) else { return nil }
        var next = entries
        for (k, cell) in cells.enumerated() { next[cell] = sown[k] }
        return next
    }

    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        let cells = ring(p.size)
        guard entries.count == p.cellCount else { return [] }
        return cells.dropFirst().filter { (entries[$0] ?? 0) > 0 }.map { PuzzleMove(from: $0, to: $0) }
    }

    // MARK: Search

    private static func key(_ seeds: [Int]) -> UInt64 {
        var k: UInt64 = 0
        for v in seeds.dropFirst() { k = k << 4 | UInt64(v) }
        return k
    }

    /// The fewest sowings that put every seed in the store, as ring positions, if that takes
    /// no more than `budget`.
    static func fewestSowings(_ seeds: [Int], budget: Int) -> [Int]? {
        guard seeds.count >= 2, seeds.count - 1 <= 16, seeds.reduce(0, +) <= maxSeeds else { return nil }
        if seeds.dropFirst().allSatisfy({ $0 == 0 }) { return [] }
        var seen: Set<UInt64> = [key(seeds)]
        var frontier: [(seeds: [Int], path: [Int])] = [(seeds, [])]
        for _ in 0..<max(0, budget) {
            var next: [(seeds: [Int], path: [Int])] = []
            for (state, path) in frontier {
                for pit in 1..<state.count where state[pit] > 0 {
                    guard let sown = sow(state, from: pit) else { continue }
                    if sown.dropFirst().allSatisfy({ $0 == 0 }) { return path + [pit] }
                    if seen.insert(key(sown)).inserted { next.append((sown, path + [pit])) }
                }
            }
            frontier = next
            if frontier.isEmpty { break }
        }
        return nil
    }

    /// A way to finish from these entries within `budget` sowings, as moves.
    static func solve(_ p: Puzzle, entries: [Int?], budget: Int) -> [PuzzleMove]? {
        let cells = ring(p.size)
        guard entries.count == p.cellCount,
              let plan = fewestSowings(ringSeeds(entries, n: p.size), budget: budget) else { return nil }
        return plan.map { PuzzleMove(from: cells[$0], to: cells[$0]) }
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (n, total, slack) = shape(for: difficulty)
        let cells = ring(n)
        while true {
            var seeds = [Int](repeating: 0, count: cells.count)
            for _ in 0..<total { seeds[1 + rng.int(below: cells.count - 1)] += 1 }
            // Any position can be finished; 64 sowings is far more than these boards need.
            guard let best = fewestSowings(seeds, budget: 64), best.count >= 3 else { continue }
            let limit = best.count + slack
            var layout = [Int](repeating: -1, count: n * n)
            var givens = [Int?](repeating: 0, count: n * n)
            var solution = [Int](repeating: 0, count: n * n)
            for (k, cell) in cells.enumerated() {
                layout[cell] = k == store ? limit : seeds[k]
                givens[cell] = nil
            }
            solution[cells[store]] = total
            return Puzzle(kind: .sowing, difficulty: difficulty, seed: seed, size: n,
                          givens: givens, solution: solution, layout: layout)
        }
    }

    // MARK: Validation

    static func startEntries(_ p: Puzzle) -> [Int?] {
        let layout = p.layout ?? []
        let cells = ring(p.size)
        return (0..<p.cellCount).map { i in
            if let given = p.givens[i] { return given }
            guard layout.indices.contains(i), let k = cells.firstIndex(of: i) else { return 0 }
            return k == store ? 0 : max(0, layout[i])
        }
    }

    /// Ring cells are open and inside cells given 0, seeds fit the board, and the solution has
    /// every seed in the store.
    static func isWellFormed(_ p: Puzzle) -> Bool {
        let n = p.size
        guard n >= 3, let layout = p.layout, layout.count == n * n else { return false }
        let cells = Set(ring(n))
        for i in 0..<(n * n) {
            if cells.contains(i) {
                if p.givens[i] != nil || layout[i] < 0 { return false }
            } else if layout[i] != -1 || p.givens[i] != 0 || p.solution[i] != 0 {
                return false
            }
        }
        let start = startEntries(p).compactMap { $0 }.reduce(0, +)
        let storeCell = ring(n)[store]
        return limit(p) > 0 && start > 0 && start <= maxSeeds && p.solution[storeCell] == start
            && p.solution.reduce(0, +) == start
    }

    /// A finish within the limit exists.
    static func isSolvable(_ p: Puzzle) -> Bool {
        solve(p, entries: startEntries(p), budget: limit(p)) != nil
    }
}
