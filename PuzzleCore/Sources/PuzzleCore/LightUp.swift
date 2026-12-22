import Foundation

/// Light Up: a grid of white cells and black walls. Put bulbs in white cells so that every white
/// cell is lit. A bulb lights its row and column until a wall stops it, no bulb may light another,
/// and a numbered wall has exactly that many bulbs on its four sides.
///
/// `Puzzle.layout` holds each cell: `white` (-1), `plainWall` (-2) or a numbered wall (0…4).
/// Walls are given (value 0); in white cells 1 is a bulb and 0 a cross.
enum LightUp {
    static let white = -1
    static let plainWall = -2

    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner: 6
        case .easy: 7
        case .medium: 8
        case .hard: 10
        case .expert: 12
        }
    }

    /// The fixed geometry of a grid: which cells each white cell can see.
    struct Board {
        let n: Int
        let layout: [Int]
        let segments: [[Int]]
        let rowSegment: [Int]
        let columnSegment: [Int]

        init(n: Int, layout: [Int]) {
            self.n = n
            self.layout = layout
            var segments: [[Int]] = []
            var rowSegment = [Int](repeating: -1, count: n * n), columnSegment = rowSegment
            for vertical in [false, true] {
                for a in 0..<n {
                    var run: [Int] = []
                    for b in 0...n {
                        let i = b < n ? (vertical ? b * n + a : a * n + b) : -1
                        if i >= 0, layout[i] == LightUp.white {
                            run.append(i)
                        } else if !run.isEmpty {
                            for j in run {
                                if vertical { columnSegment[j] = segments.count } else { rowSegment[j] = segments.count }
                            }
                            segments.append(run)
                            run = []
                        }
                    }
                }
            }
            self.segments = segments
            self.rowSegment = rowSegment
            self.columnSegment = columnSegment
        }

        func isWhite(_ i: Int) -> Bool { layout[i] == LightUp.white }

        /// Every white cell a bulb at `i` would light, `i` included.
        func sight(_ i: Int) -> [Int] {
            guard isWhite(i) else { return [] }
            return segments[rowSegment[i]] + segments[columnSegment[i]].filter { $0 != i }
        }

        func whiteNeighbours(_ i: Int) -> [Int] { MapColouring.neighbours(i, n: n).filter(isWhite) }

        var numberedWalls: [Int] { layout.indices.filter { layout[$0] >= 0 } }
    }

    enum Reason: Equatable {
        /// A bulb already lights this cell.
        case bulbSees(bulb: Int)
        /// The wall's number is met, so its other neighbours stay dark.
        case wallFull(wall: Int)
        /// The wall needs a bulb in every open neighbour.
        case wallNeedsAll(wall: Int)
        /// Only this cell can still light `cell`.
        case onlyLight(cell: Int)
    }

    struct Deduction: Equatable {
        let cell: Int
        let bulb: Bool
        let reason: Reason
    }

    enum Step: Equatable {
        case deduce(Deduction)
        case contradiction
    }

    /// State per cell: -1 undecided, 1 bulb, 0 no bulb. Walls are ignored.
    static func next(_ b: Board, _ st: [Int]) -> Step? {
        for i in st.indices where b.isWhite(i) && st[i] == 1 {
            for j in b.sight(i) where j != i {
                if st[j] == 1 { return .contradiction }
                if st[j] == -1 { return .deduce(Deduction(cell: j, bulb: false, reason: .bulbSees(bulb: i))) }
            }
        }
        for w in b.numberedWalls {
            let around = b.whiteNeighbours(w)
            let bulbs = around.filter { st[$0] == 1 }.count
            let open = around.filter { st[$0] == -1 }
            if bulbs > b.layout[w] || bulbs + open.count < b.layout[w] { return .contradiction }
            guard let first = open.first else { continue }
            if bulbs == b.layout[w] { return .deduce(Deduction(cell: first, bulb: false, reason: .wallFull(wall: w))) }
            if bulbs + open.count == b.layout[w] { return .deduce(Deduction(cell: first, bulb: true, reason: .wallNeedsAll(wall: w))) }
        }
        for i in st.indices where b.isWhite(i) {
            let seen = b.sight(i)
            if seen.contains(where: { st[$0] == 1 }) { continue }
            let can = seen.filter { st[$0] == -1 }
            if can.isEmpty { return .contradiction }
            if can.count == 1 { return .deduce(Deduction(cell: can[0], bulb: true, reason: .onlyLight(cell: i))) }
        }
        return nil
    }

    /// Applies deductions until none is left. False on a contradiction.
    static func propagate(_ b: Board, _ st: inout [Int]) -> Bool {
        while let step = next(b, st) {
            switch step {
            case .contradiction: return false
            case .deduce(let d): st[d.cell] = d.bulb ? 1 : 0
            }
        }
        return true
    }

    static func startState(_ b: Board) -> [Int] { b.layout.map { $0 == white ? -1 : 0 } }

    static func solvableByLogic(_ b: Board) -> Bool {
        var st = startState(b)
        return propagate(b, &st) && st.indices.allSatisfy { !b.isWhite($0) || st[$0] != -1 }
    }

    static func countSolutions(_ b: Board, limit: Int = 2) -> Int {
        var count = 0
        func search(_ start: [Int]) {
            guard count < limit else { return }
            var st = start
            guard propagate(b, &st) else { return }
            guard let i = st.indices.first(where: { b.isWhite($0) && st[$0] == -1 }) else {
                count += 1
                return
            }
            for v in [1, 0] {
                var trial = st
                trial[i] = v
                search(trial)
            }
        }
        search(startState(b))
        return count
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        while true {
            // Walls in rotational symmetry, as in printed puzzles.
            var layout = [Int](repeating: white, count: n * n)
            for i in 0..<(n * n) where i <= n * n - 1 - i && rng.unit() < 0.2 {
                layout[i] = plainWall
                layout[n * n - 1 - i] = plainWall
            }
            guard layout.contains(white) else { continue }
            let b = Board(n: n, layout: layout)
            // Bulbs only on unlit cells, so none lights another, until every cell is lit.
            var bulb = [Int](repeating: 0, count: n * n)
            var lit = [Bool](repeating: false, count: n * n)
            for i in rng.shuffled(layout.indices.filter { layout[$0] == white }) where !lit[i] {
                bulb[i] = 1
                for j in b.sight(i) { lit[j] = true }
            }
            for w in layout.indices where layout[w] != white {
                layout[w] = MapColouring.neighbours(w, n: n).filter { bulb[$0] == 1 }.count
            }
            func ok(_ l: [Int]) -> Bool {
                let board = Board(n: n, layout: l)
                return difficulty >= .hard ? countSolutions(board) == 1 : solvableByLogic(board)
            }
            guard ok(layout) else { continue }
            // Take away wall numbers while the grid still has its one answer (by logic below hard).
            for w in rng.shuffled(layout.indices.filter { layout[$0] >= 0 }) {
                let k = layout[w]
                layout[w] = plainWall
                if !ok(layout) { layout[w] = k }
            }
            return Puzzle(kind: .lightUp, difficulty: difficulty, seed: seed, size: n,
                          givens: layout.map { $0 == white ? nil : 0 }, solution: bulb, layout: layout)
        }
    }

    static func isValidSolution(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        guard layout.count == n * n, s.count == n * n, layout.allSatisfy({ (-2...4).contains($0) }) else { return false }
        let b = Board(n: n, layout: layout)
        for i in s.indices {
            if !b.isWhite(i) {
                if s[i] != 0 { return false }
                if layout[i] >= 0 && b.whiteNeighbours(i).filter({ s[$0] == 1 }).count != layout[i] { return false }
                continue
            }
            guard s[i] == 0 || s[i] == 1 else { return false }
            let others = b.sight(i).filter { $0 != i && s[$0] == 1 }.count
            if s[i] == 1 && others > 0 { return false }
            if s[i] == 0 && others == 0 { return false }
        }
        return true
    }

    static func board(_ p: Puzzle) -> Board { Board(n: p.size, layout: p.layout ?? []) }

    /// Bulbs that light another bulb, and numbered walls with too many bulbs (or the wrong number
    /// once every neighbour is decided).
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let b = board(p)
        guard b.layout.count == p.cellCount else { return [] }
        var bad = Set<Int>()
        for i in entries.indices where b.isWhite(i) && entries[i] == 1 {
            if b.sight(i).contains(where: { $0 != i && entries[$0] == 1 }) { bad.insert(i) }
        }
        for w in b.numberedWalls {
            let around = b.whiteNeighbours(w)
            let bulbs = around.filter { entries[$0] == 1 }.count
            if bulbs > b.layout[w] || (around.allSatisfy { entries[$0] != nil } && bulbs != b.layout[w]) { bad.insert(w) }
        }
        return bad
    }

    /// The player's marks as solver state.
    static func state(_ s: GameSession) -> [Int] {
        s.entries.indices.map { i in s.puzzle.layout?[i] == white ? (s.entries[i] ?? -1) : 0 }
    }

    /// White cells lit by a bulb on the board, for drawing.
    static func litCells(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let b = board(p)
        guard b.layout.count == p.cellCount else { return [] }
        return Set(entries.indices.filter { b.isWhite($0) && entries[$0] == 1 }.flatMap { b.sight($0) })
    }
}
