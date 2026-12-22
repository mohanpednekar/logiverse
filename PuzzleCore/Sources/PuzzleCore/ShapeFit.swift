import Foundation

/// A square of a piece, relative to the piece's top-left.
public struct GridPoint: Hashable, Comparable, Sendable {
    public let row: Int
    public let column: Int

    public init(_ row: Int, _ column: Int) {
        self.row = row
        self.column = column
    }

    public static func < (a: GridPoint, b: GridPoint) -> Bool { (a.row, a.column) < (b.row, b.column) }
}

/// Shape fitting, a grid take on the tangram: fit every piece into the outline, using each
/// piece once. Pieces may be turned and flipped.
///
/// The generator grows the pieces inside the grid, so the outline is always exactly covered by
/// them, then keeps only puzzles whose outline can be filled in one way alone. No two pieces
/// share a shape, so a single tiling also means a single answer. The validator counts the
/// tilings itself.
///
/// Cells outside the outline are given as 0. The solution holds each cell's piece number
/// (1, 2, …); the pieces' shapes come from it, and entries use the same numbers.
enum ShapeFit {
    static func shape(for difficulty: Difficulty) -> (n: Int, pieces: [Int]) {
        switch difficulty {
        case .beginner, .easy: (5, [3, 4, 4, 5])
        case .medium: (6, [4, 4, 5, 5, 4])
        case .hard: (7, [4, 5, 5, 5, 5, 4, 3])
        case .expert: (8, [5, 5, 5, 5, 5, 4, 4, 3])
        }
    }

    // MARK: Shapes

    static func normalized(_ cells: [GridPoint]) -> [GridPoint] {
        let r0 = cells.map(\.row).min() ?? 0, c0 = cells.map(\.column).min() ?? 0
        return cells.map { GridPoint($0.row - r0, $0.column - c0) }.sorted()
    }

    /// Every distinct way to turn and flip a shape, each normalized and sorted.
    static func orientations(_ cells: [GridPoint]) -> [[GridPoint]] {
        var out = Set<[GridPoint]>()
        var current = cells
        for _ in 0..<2 {
            for _ in 0..<4 {
                current = current.map { GridPoint($0.column, -$0.row) }
                out.insert(normalized(current))
            }
            current = current.map { GridPoint($0.row, -$0.column) }
        }
        return out.sorted { $0.lexicographicallyPrecedes($1) }
    }

    /// One fixed representative per shape, whatever its turn or flip.
    static func canonical(_ cells: [GridPoint]) -> [GridPoint] {
        orientations(cells).first ?? []
    }

    /// The pieces of a puzzle, from its solution: piece k's squares, normalized.
    static func pieces(of solution: [Int], n: Int) -> [[GridPoint]] {
        let count = solution.max() ?? 0
        guard count > 0 else { return [] }
        return (1...count).map { k in
            normalized((0..<(n * n)).filter { solution[$0] == k }.map { GridPoint($0 / n, $0 % n) })
        }
    }

    private static func isConnected(_ cells: [Int], n: Int) -> Bool {
        guard let first = cells.first else { return false }
        let set = Set(cells)
        var seen: Set<Int> = [first]
        var stack = [first]
        while let cell = stack.popLast() {
            let r = cell / n, c = cell % n
            for (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                let r2 = r + dr, c2 = c + dc
                let next = r2 * n + c2
                guard (0..<n).contains(r2), (0..<n).contains(c2), set.contains(next), !seen.contains(next) else { continue }
                seen.insert(next)
                stack.append(next)
            }
        }
        return seen.count == set.count
    }

    // MARK: Counting

    /// The number of ways to fill `region` with every piece exactly once, capped at `limit`.
    /// Exact cover by backtracking: always fill the first empty cell of the region.
    static func countTilings(region: [Bool], n: Int, pieces: [[GridPoint]], limit: Int = 2) -> Int {
        let orients = pieces.map { orientations($0) }
        let cells = (0..<(n * n)).filter { region[$0] }
        guard cells.count == pieces.reduce(0, { $0 + $1.count }) else { return 0 }
        var filled = [Bool](repeating: false, count: n * n)
        var used = [Bool](repeating: false, count: pieces.count)
        var count = 0

        func fill() {
            guard let first = cells.first(where: { !filled[$0] }) else {
                count += 1
                return
            }
            let r0 = first / n, c0 = first % n
            for k in pieces.indices where !used[k] {
                for shape in orients[k] {
                    // The shape's first square (in reading order) goes on the first empty cell.
                    let anchor = shape[0]
                    var placed: [Int] = []
                    var fits = true
                    for square in shape {
                        let r = r0 + square.row - anchor.row, c = c0 + square.column - anchor.column
                        let cell = r * n + c
                        guard (0..<n).contains(r), (0..<n).contains(c), region[cell], !filled[cell] else {
                            fits = false
                            break
                        }
                        placed.append(cell)
                    }
                    guard fits else { continue }
                    used[k] = true
                    for cell in placed { filled[cell] = true }
                    fill()
                    for cell in placed { filled[cell] = false }
                    used[k] = false
                    if count >= limit { return }
                }
            }
        }
        fill()
        return count
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (n, sizes) = shape(for: difficulty)
        while true {
            guard let owner = grow(n: n, sizes: sizes, rng: &rng) else { continue }
            let parts = pieces(of: owner, n: n)
            guard Set(parts.map { canonical($0) }).count == parts.count else { continue }
            guard countTilings(region: owner.map { $0 > 0 }, n: n, pieces: parts) == 1 else { continue }
            return Puzzle(kind: .shapeFit, difficulty: difficulty, seed: seed, size: n,
                          givens: owner.map { $0 == 0 ? 0 : nil }, solution: owner)
        }
    }

    /// Grows the pieces one after another, each starting next to the ones before, so the
    /// outline is one connected shape. Returns each cell's piece number, or nil on a dead end.
    private static func grow(n: Int, sizes: [Int], rng: inout SeededRandom) -> [Int]? {
        var owner = [Int](repeating: 0, count: n * n)
        func frontier(of cells: [Int]) -> [Int] {
            var out: [Int] = []
            for cell in cells {
                let r = cell / n, c = cell % n
                for (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)] {
                    let r2 = r + dr, c2 = c + dc
                    let next = r2 * n + c2
                    if (0..<n).contains(r2), (0..<n).contains(c2), owner[next] == 0, !out.contains(next) {
                        out.append(next)
                    }
                }
            }
            return out
        }
        for (index, size) in sizes.enumerated() {
            let id = index + 1
            let start: Int
            if index == 0 {
                start = rng.int(below: n * n)
            } else {
                let options = frontier(of: (0..<(n * n)).filter { owner[$0] > 0 })
                guard !options.isEmpty else { return nil }
                start = options[rng.int(below: options.count)]
            }
            owner[start] = id
            var cells = [start]
            while cells.count < size {
                let options = frontier(of: cells)
                guard !options.isEmpty else { return nil }
                let next = options[rng.int(below: options.count)]
                owner[next] = id
                cells.append(next)
            }
        }
        return owner
    }

    // MARK: Validation and rules

    /// Pieces are numbered 1…k, each connected and of its own shape, and the outside is given.
    static func isValidSolution(n: Int, _ s: [Int], givens: [Int?]) -> Bool {
        guard s.count == n * n, let count = s.max(), count >= 2 else { return false }
        for i in 0..<(n * n) where (s[i] == 0) != (givens[i] == 0) { return false }
        var shapes: [[GridPoint]] = []
        for k in 1...count {
            let cells = (0..<(n * n)).filter { s[$0] == k }
            guard isConnected(cells, n: n) else { return false }
            shapes.append(canonical(cells.map { GridPoint($0 / n, $0 % n) }))
        }
        return Set(shapes).count == shapes.count
    }

    static func countSolutions(_ p: Puzzle) -> Int {
        countTilings(region: p.solution.map { $0 > 0 }, n: p.size, pieces: pieces(of: p.solution, n: p.size))
    }

    /// A piece that has more squares placed than it has, or all its squares placed in the wrong
    /// shape. Shapes are public (they are drawn in the tray), so this reveals nothing hidden.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var bad = Set<Int>()
        for (index, shape) in pieces(of: p.solution, n: n).enumerated() {
            let cells = (0..<(n * n)).filter { entries[$0] == index + 1 && p.givens[$0] == nil }
            if cells.count > shape.count
                || (cells.count == shape.count
                    && canonical(cells.map { GridPoint($0 / n, $0 % n) }) != canonical(shape)) {
                bad.formUnion(cells)
            }
        }
        return bad
    }

    /// Pieces (as zero-based indices) whose squares are all placed, in the right shape.
    static func placedPieces(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var done = Set<Int>()
        for (index, shape) in pieces(of: p.solution, n: n).enumerated() {
            let cells = (0..<(n * n)).filter { entries[$0] == index + 1 }
            if cells.count == shape.count && canonical(cells.map { GridPoint($0 / n, $0 % n) }) == canonical(shape) {
                done.insert(index)
            }
        }
        return done
    }
}
