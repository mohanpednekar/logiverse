import Foundation

/// Original 3×3 sliding tiles. Zero is the blank. The fixed v1 graph contains exactly 9!/2 reachable positions.
enum SlidingTiles {
    static let goal = Array(1...8) + [0]
    static let neighbors: [[Int]] = (0..<9).map { i in
        let row = i / 3, col = i % 3
        return (0..<9).filter { j in abs(row - j / 3) + abs(col - j % 3) == 1 }
    }
    static func band(_ d: Difficulty) -> ClosedRange<Int> {
        switch d { case .beginner: 4...6; case .easy: 8...10; case .medium: 12...15; case .hard: 18...21; case .expert: 24...28 }
    }
    private static func slack(_ d: Difficulty) -> Int {
        switch d { case .beginner: 12; case .easy: 10; case .medium: 8; case .hard: 6; case .expert: 4 }
    }
    private static func pack(_ v: [Int]) -> UInt64 { v.enumerated().reduce(0) { $0 | (UInt64($1.element) << ($1.offset * 4)) } }
    private static func unpack(_ v: UInt64) -> [Int] { (0..<9).map { Int((v >> ($0 * 4)) & 15) } }
    private static func swap(_ v: UInt64, blank: Int, tile: Int) -> UInt64 {
        let value = (v >> (tile * 4)) & 15
        return v ^ (value << (tile * 4)) ^ (value << (blank * 4))
    }
    private struct Table: Sendable { let distance: [UInt64: UInt8]; let layers: [[UInt64]] }
    private static let table: Table = {
        let root = pack(goal)
        var distance: [UInt64: UInt8] = [root: 0]
        var layers = [[UInt64]](repeating: [], count: 32)
        layers[0] = [root]
        for d in 0..<31 {
            for v in layers[d] {
                let blank = unpack(v).firstIndex(of: 0)!
                for tile in neighbors[blank] {
                    let next = swap(v, blank: blank, tile: tile)
                    if distance[next] == nil { distance[next] = UInt8(d + 1); layers[d + 1].append(next) }
                }
            }
        }
        return Table(distance: distance, layers: layers)
    }()
    private static func valid(_ entries: [Int?]) -> [Int]? {
        let values = entries.compactMap { $0 }
        return entries.count == 9 && values.count == 9 && values.sorted() == Array(0...8) ? values : nil
    }
    static func distance(_ entries: [Int?]) -> Int? {
        guard let values = valid(entries) else { return nil }
        return table.distance[pack(values)].map(Int.init)
    }
    static func startEntries(_ p: Puzzle) -> [Int?] {
        guard let layout = p.layout, layout.count == p.cellCount else { return Array(repeating: nil, count: p.cellCount) }
        return layout.map(Optional.some)
    }
    static func limit(_ p: Puzzle) -> Int { (distance(startEntries(p)) ?? 0) + slack(p.difficulty) }
    static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        guard p.size == 3, let values = valid(entries), values != goal, let blank = values.firstIndex(of: 0) else { return [] }
        return neighbors[blank].map { PuzzleMove(from: $0, to: blank) }
    }
    static func result(of move: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        guard legalMoves(in: p, entries: entries).contains(move) else { return nil }
        var result = entries; result.swapAt(move.from, move.to); return result
    }
    static func next(in p: Puzzle, entries: [Int?], budget: Int) -> PuzzleMove? {
        guard let d = distance(entries), d > 0, d <= budget else { return nil }
        return legalMoves(in: p, entries: entries).first { move in
            guard let next = result(of: move, in: p, entries: entries) else { return false }
            return distance(next) == d - 1
        }
    }
    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let range = band(difficulty), d = range.lowerBound + rng.int(below: range.count)
        let positions = table.layers[d]
        return Puzzle(kind: .slidingTiles, difficulty: difficulty, seed: seed, size: 3,
                      givens: Array(repeating: nil, count: 9), solution: goal, layout: unpack(positions[rng.int(below: positions.count)]))
    }
    static func isWellFormed(_ p: Puzzle) -> Bool {
        guard p.size == 3, p.givens.count == 9, p.givens.allSatisfy({ $0 == nil }), p.solution == goal,
              p.layout?.count == 9, let d = distance(startEntries(p)) else { return false }
        return band(p.difficulty).contains(d)
    }
}
