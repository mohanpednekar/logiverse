import Foundation

/// Storehouse sowing, a solitaire puzzle on the two-row mancala games of Southeast Asia
/// (congklak in Indonesia, congkak in Malaysia, sungka in the Philippines). The board has a row
/// of pits on the player's side, a row on the far side and a storehouse at the right end.
///
/// Tap a pit on your own row to lift its seeds and drop them one by one along your row, into
/// the storehouse, then right to left along the far row and back onto your row. Where the last
/// seed lands decides what happens next:
/// - in the storehouse: the sowing ends;
/// - in a pit that already had seeds: lift them all and keep sowing;
/// - in an empty pit on your row: it captures, moving that seed and every seed in the pit
///   opposite into the storehouse, and the sowing ends;
/// - in an empty pit on the far row: the sowing ends.
/// Goal: every seed in the storehouse within the move limit.
///
/// The generator finds the fewest sowings by breadth-first search and sets the limit from it;
/// the validator searches again to prove a finish within the limit exists.
///
/// Board: an n×n grid with n = pits per row + 1. Row 0 holds the far pits (columns 0…k-1),
/// row 1 the player's pits, and cell (1, k) the storehouse. `Puzzle.layout`: seeds in each pit
/// at the start, -1 for cells off the board, and the move limit in the storehouse's cell. Cells
/// off the board are given as 0. The solution has every seed in the storehouse.
enum StorehouseSowing {
    static func shape(for difficulty: Difficulty) -> (pits: Int, seeds: Int, slack: Int) {
        switch difficulty {
        case .beginner: (3, 6, 4)
        case .easy: (3, 6, 3)
        case .medium: (4, 8, 2)
        case .hard: (5, 11, 1)
        case .expert: (5, 12, 0)
        }
    }

    /// Seeds are packed four bits a pit for the search, so a board holds at most 15.
    static let maxSeeds = 15

    static func pitsPerRow(_ n: Int) -> Int { n - 1 }

    /// The board's cells in sowing order, storehouse first: the far row right to left, then the
    /// player's row left to right (which leads back into the storehouse).
    static func path(_ n: Int) -> [Int] {
        let k = pitsPerRow(n)
        guard k >= 1 else { return [] }
        return [n + k] + stride(from: k - 1, through: 0, by: -1).map { $0 } + (0..<k).map { n + $0 }
    }

    static let store = 0

    /// Path positions of the player's pits.
    static func ownPits(_ k: Int) -> ClosedRange<Int> { (k + 1)...(2 * k) }

    /// The far pit across from the player's pit at path position `pos`.
    static func opposite(_ pos: Int, k: Int) -> Int {
        // Own pit in column c sits at k + 1 + c; the far pit in column c at k - c.
        let column = pos - (k + 1)
        return k - column
    }

    static func limit(_ p: Puzzle) -> Int {
        guard let layout = p.layout, !layout.isEmpty else { return 0 }
        return layout[path(p.size)[store]]
    }

    // MARK: Sowing

    /// Sows the player's pit at path position `start` (seed counts in path order). Nil if the
    /// pit is empty or not on the player's row.
    static func sow(_ seeds: [Int], from start: Int) -> [Int]? {
        let length = seeds.count
        let k = (length - 1) / 2
        guard ownPits(k).contains(start), seeds[start] > 0 else { return nil }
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
            if at == store { return s }
            if s[at] > 1 {
                pit = at // a pit that had seeds: carry on
                continue
            }
            if ownPits(k).contains(at) {
                // An empty pit on your row captures across.
                let across = opposite(at, k: k)
                s[store] += s[at] + s[across]
                s[at] = 0
                s[across] = 0
            }
            return s
        }
    }

    private static func pathSeeds(_ entries: [Int?], n: Int) -> [Int] {
        path(n).map { entries.indices.contains($0) ? entries[$0] ?? 0 : 0 }
    }

    static func result(of move: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        let cells = path(p.size)
        guard entries.count == p.cellCount, let start = cells.firstIndex(of: move.from),
              let sown = sow(pathSeeds(entries, n: p.size), from: start) else { return nil }
        var next = entries
        for (k, cell) in cells.enumerated() { next[cell] = sown[k] }
        return next
    }

    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        let cells = path(p.size)
        let k = pitsPerRow(p.size)
        guard entries.count == p.cellCount, cells.count == 2 * k + 1 else { return [] }
        return ownPits(k).map { cells[$0] }.filter { (entries[$0] ?? 0) > 0 }.map { PuzzleMove(from: $0, to: $0) }
    }

    // MARK: Search

    private static func key(_ seeds: [Int]) -> UInt64 {
        var k: UInt64 = 0
        for v in seeds.dropFirst() { k = k << 4 | UInt64(v) }
        return k
    }

    /// The fewest sowings that put every seed in the storehouse, as path positions, if that
    /// takes no more than `budget`.
    static func fewestSowings(_ seeds: [Int], budget: Int) -> [Int]? {
        let k = (seeds.count - 1) / 2
        guard seeds.count == 2 * k + 1, k >= 1, seeds.count - 1 <= 16, seeds.reduce(0, +) <= maxSeeds else { return nil }
        if seeds.dropFirst().allSatisfy({ $0 == 0 }) { return [] }
        var seen: Set<UInt64> = [key(seeds)]
        var frontier: [(seeds: [Int], path: [Int])] = [(seeds, [])]
        for _ in 0..<max(0, budget) {
            var next: [(seeds: [Int], path: [Int])] = []
            for (state, steps) in frontier {
                for pit in ownPits(k) where state[pit] > 0 {
                    guard let sown = sow(state, from: pit) else { continue }
                    if sown.dropFirst().allSatisfy({ $0 == 0 }) { return steps + [pit] }
                    if seen.insert(key(sown)).inserted { next.append((sown, steps + [pit])) }
                }
            }
            frontier = next
            if frontier.isEmpty { break }
        }
        return nil
    }

    /// A way to finish from these entries within `budget` sowings, as moves.
    static func solve(_ p: Puzzle, entries: [Int?], budget: Int) -> [PuzzleMove]? {
        let cells = path(p.size)
        guard entries.count == p.cellCount,
              let plan = fewestSowings(pathSeeds(entries, n: p.size), budget: budget) else { return nil }
        return plan.map { PuzzleMove(from: cells[$0], to: cells[$0]) }
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (k, total, slack) = shape(for: difficulty)
        let n = k + 1
        let cells = path(n)
        while true {
            var seeds = [Int](repeating: 0, count: cells.count)
            for _ in 0..<total { seeds[1 + rng.int(below: cells.count - 1)] += 1 }
            // Some positions can't be finished at all (seeds stranded on the far row); 40
            // sowings is far more than any finishable board here needs.
            guard let best = fewestSowings(seeds, budget: 40), best.count >= 3 else { continue }
            let limit = best.count + slack
            var layout = [Int](repeating: -1, count: n * n)
            var givens = [Int?](repeating: 0, count: n * n)
            var solution = [Int](repeating: 0, count: n * n)
            for (i, cell) in cells.enumerated() {
                layout[cell] = i == store ? limit : seeds[i]
                givens[cell] = nil
            }
            solution[cells[store]] = total
            return Puzzle(kind: .storehouseSowing, difficulty: difficulty, seed: seed, size: n,
                          givens: givens, solution: solution, layout: layout)
        }
    }

    // MARK: Validation

    static func startEntries(_ p: Puzzle) -> [Int?] {
        let layout = p.layout ?? []
        let cells = path(p.size)
        return (0..<p.cellCount).map { i in
            if let given = p.givens[i] { return given }
            guard layout.indices.contains(i), let k = cells.firstIndex(of: i) else { return 0 }
            return k == store ? 0 : max(0, layout[i])
        }
    }

    /// Board cells are open and the rest given 0, seeds fit, and the solution has every seed in
    /// the storehouse.
    static func isWellFormed(_ p: Puzzle) -> Bool {
        let n = p.size
        guard n >= 2, let layout = p.layout, layout.count == n * n else { return false }
        let cells = Set(path(n))
        for i in 0..<(n * n) {
            if cells.contains(i) {
                if p.givens[i] != nil || layout[i] < 0 { return false }
            } else if layout[i] != -1 || p.givens[i] != 0 || p.solution[i] != 0 {
                return false
            }
        }
        let start = startEntries(p).compactMap { $0 }.reduce(0, +)
        let storeCell = path(n)[store]
        return limit(p) > 0 && start > 0 && start <= maxSeeds && p.solution[storeCell] == start
            && p.solution.reduce(0, +) == start
    }

    /// A finish within the limit exists.
    static func isSolvable(_ p: Puzzle) -> Bool {
        solve(p, entries: startEntries(p), budget: limit(p)) != nil
    }
}
