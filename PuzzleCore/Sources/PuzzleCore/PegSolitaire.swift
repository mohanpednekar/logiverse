import Foundation

/// Peg solitaire: jump a peg over a neighbour into an empty hole straight beyond it, and take
/// the jumped peg away. Finish with one peg, in the marked hole.
///
/// Each start position is built backwards from the finish (one peg in the target hole, then
/// random "un-jumps"), so it is solvable by construction. The validator doesn't rely on that:
/// it searches for a winning sequence itself.
///
/// `Puzzle.layout`: 0 = not part of the board, 1 = a hole that starts empty, 2 = a hole that
/// starts with a peg. Cells off the board are given as 0. Entries: 1 = peg, 0 = empty hole.
/// The solution has a single 1 in the target hole.
enum PegSolitaire {
    /// The board's holes for each difficulty, and how many jumps the solution takes.
    static func shape(for difficulty: Difficulty) -> (n: Int, holes: [Bool], jumps: Int) {
        switch difficulty {
        case .beginner, .easy:
            // A 5×5 square with its corners cut: 21 holes.
            let n = 5
            let holes = (0..<(n * n)).map { i in
                let r = i / n, c = i % n
                return !((r == 0 || r == n - 1) && (c == 0 || c == n - 1))
            }
            return (n, holes, difficulty == .beginner ? 4 : 6)
        case .medium:
            return (7, crossBoard(french: false), 9)
        case .hard:
            return (7, crossBoard(french: true), 13)
        case .expert:
            return (7, crossBoard(french: true), 16)
        }
    }

    /// The English 33-hole cross, or the French 37-hole board, which adds one hole in each
    /// inner corner.
    static func crossBoard(french: Bool) -> [Bool] {
        (0..<49).map { i in
            let r = i / 7, c = i % 7
            if (2...4).contains(r) || (2...4).contains(c) { return true }
            return french && (r == 1 || r == 5) && (c == 1 || c == 5)
        }
    }

    /// Every straight line of three holes, as (from, over, to), in both directions.
    static func lines(n: Int, holes: [Bool]) -> [(from: Int, over: Int, to: Int)] {
        var out: [(from: Int, over: Int, to: Int)] = []
        for cell in 0..<(n * n) where holes[cell] {
            let r = cell / n, c = cell % n
            for (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                let r2 = r + 2 * dr, c2 = c + 2 * dc
                guard (0..<n).contains(r2), (0..<n).contains(c2) else { continue }
                let over = (r + dr) * n + c + dc, to = r2 * n + c2
                if holes[over] && holes[to] { out.append((cell, over, to)) }
            }
        }
        return out
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (n, holes, jumps) = shape(for: difficulty)
        let all = lines(n: n, holes: holes)
        let holeCells = (0..<(n * n)).filter { holes[$0] }
        while true {
            let target = holeCells[rng.int(below: holeCells.count)]
            var pegs = [Bool](repeating: false, count: n * n)
            pegs[target] = true
            var made = 0
            while made < jumps {
                // Un-jump: a peg at `to` goes back to `from` and the jumped peg returns.
                let options = all.filter { pegs[$0.to] && !pegs[$0.over] && !pegs[$0.from] }
                guard !options.isEmpty else { break }
                let pick = options[rng.int(below: options.count)]
                pegs[pick.to] = false
                pegs[pick.over] = true
                pegs[pick.from] = true
                made += 1
            }
            guard made == jumps else { continue }
            return Puzzle(
                kind: .pegSolitaire, difficulty: difficulty, seed: seed, size: n,
                givens: (0..<(n * n)).map { holes[$0] ? nil : 0 },
                solution: (0..<(n * n)).map { $0 == target ? 1 : 0 },
                layout: (0..<(n * n)).map { !holes[$0] ? 0 : (pegs[$0] ? 2 : 1) }
            )
        }
    }

    // MARK: Rules

    /// Holes are the cells the player can change; off-board cells are given 0.
    static func holes(_ p: Puzzle) -> [Bool] { p.givens.map { $0 == nil } }

    static func result(of move: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        let n = p.size
        guard entries.count == n * n, entries.indices.contains(move.from), entries.indices.contains(move.to) else { return nil }
        let isHole = holes(p)
        let r1 = move.from / n, c1 = move.from % n, r2 = move.to / n, c2 = move.to % n
        let straight = (r1 == r2 && abs(c1 - c2) == 2) || (c1 == c2 && abs(r1 - r2) == 2)
        guard straight else { return nil }
        let over = (move.from + move.to) / 2
        guard isHole[move.from], isHole[over], isHole[move.to],
              entries[move.from] == 1, entries[over] == 1, entries[move.to] == 0 else { return nil }
        var next = entries
        next[move.from] = 0
        next[over] = 0
        next[move.to] = 1
        return next
    }

    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        let n = p.size
        var out: [PuzzleMove] = []
        for cell in entries.indices where entries[cell] == 1 {
            let r = cell / n, c = cell % n
            for (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                let r2 = r + 2 * dr, c2 = c + 2 * dc
                guard (0..<n).contains(r2), (0..<n).contains(c2) else { continue }
                let move = PuzzleMove(from: cell, to: r2 * n + c2)
                if result(of: move, in: p, entries: entries) != nil { out.append(move) }
            }
        }
        return out
    }

    /// A winning sequence of jumps from this position to the target (the solution's single
    /// peg), found by depth-first search that remembers positions already known to be dead ends.
    static func solve(_ p: Puzzle, entries: [Int?]) -> [PuzzleMove]? {
        let n = p.size
        guard n * n <= 64, entries.count == n * n, p.solution.count == n * n else { return nil }
        let isHole = holes(p)
        var goal: UInt64 = 0
        for (i, v) in p.solution.enumerated() where v == 1 { goal |= 1 << UInt64(i) }
        var pegs: UInt64 = 0
        for (i, v) in entries.enumerated() where v == 1 && isHole[i] { pegs |= 1 << UInt64(i) }
        // Every jump between holes, as bit masks.
        var jumps: [(from: UInt64, over: UInt64, to: UInt64, move: PuzzleMove)] = []
        for cell in 0..<(n * n) where isHole[cell] {
            let r = cell / n, c = cell % n
            for (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                let r2 = r + 2 * dr, c2 = c + 2 * dc
                guard (0..<n).contains(r2), (0..<n).contains(c2) else { continue }
                let over = (r + dr) * n + c + dc, to = r2 * n + c2
                guard isHole[over], isHole[to] else { continue }
                jumps.append((1 << UInt64(cell), 1 << UInt64(over), 1 << UInt64(to), PuzzleMove(from: cell, to: to)))
            }
        }
        var dead = Set<UInt64>()
        var path: [PuzzleMove] = []

        func search(_ state: UInt64) -> Bool {
            if state == goal { return true }
            if state.nonzeroBitCount <= goal.nonzeroBitCount || dead.contains(state) { return false }
            for jump in jumps where state & jump.from != 0 && state & jump.over != 0 && state & jump.to == 0 {
                path.append(jump.move)
                if search((state & ~jump.from & ~jump.over) | jump.to) { return true }
                path.removeLast()
            }
            dead.insert(state)
            return false
        }
        return search(pegs) ? path : nil
    }

    /// The layout is well-formed, the board starts as the layout says, and the solution is a
    /// single peg in one of its holes.
    static func isWellFormed(_ p: Puzzle) -> Bool {
        let n = p.size
        guard n * n <= 64, let layout = p.layout, layout.count == n * n,
              layout.allSatisfy({ (0...2).contains($0) }) else { return false }
        for i in 0..<(n * n) {
            if layout[i] == 0 && (p.givens[i] != 0 || p.solution[i] != 0) { return false }
            if layout[i] != 0 && p.givens[i] != nil { return false }
        }
        let finish = (0..<(n * n)).filter { p.solution[$0] != 0 }
        return finish.count == 1 && p.solution[finish[0]] == 1 && layout[finish[0]] != 0
            && layout.filter({ $0 == 2 }).count >= 2
    }

    static func startEntries(_ p: Puzzle) -> [Int?] {
        let layout = p.layout ?? []
        return (0..<p.cellCount).map { i in
            if let given = p.givens[i] { return given }
            return layout.indices.contains(i) && layout[i] == 2 ? 1 : 0
        }
    }
}
