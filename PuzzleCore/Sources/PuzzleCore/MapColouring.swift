import Foundation

/// Map colouring, from the four colour problem (Francis Guthrie, 1852): colour every region of
/// a map with one of four colours so that regions sharing a border never match. Some regions
/// come coloured, and the rest have exactly one way to finish.
///
/// The map is an n×n grid cut into regions. `Puzzle.layout` holds each cell's region number
/// (0, 1, …). Values are colours 1…4, the same in every cell of a region; givens colour whole
/// regions. Regions are grown at random from seed cells, so each one is connected.
enum MapColouring {
    static let colours = 4

    static func shape(for difficulty: Difficulty) -> (n: Int, regions: Int) {
        switch difficulty {
        case .beginner: (5, 7)
        case .easy: (6, 10)
        case .medium: (7, 14)
        case .hard: (9, 22)
        case .expert: (10, 26)
        }
    }

    // MARK: Map

    /// Grows `count` connected regions over an n×n grid.
    static func growRegions(n: Int, count: Int, rng: inout SeededRandom) -> [Int] {
        var region = [Int](repeating: -1, count: n * n)
        for (k, cell) in rng.shuffled(Array(0..<(n * n))).prefix(count).enumerated() { region[cell] = k }
        while region.contains(-1) {
            var edges: [(from: Int, to: Int)] = []
            for i in 0..<(n * n) where region[i] >= 0 {
                for j in neighbours(i, n: n) where region[j] < 0 { edges.append((i, j)) }
            }
            let pick = edges[rng.int(below: edges.count)]
            region[pick.to] = region[pick.from]
        }
        return region
    }

    static func neighbours(_ i: Int, n: Int) -> [Int] {
        let r = i / n, c = i % n
        var out: [Int] = []
        if r > 0 { out.append(i - n) }
        if r < n - 1 { out.append(i + n) }
        if c > 0 { out.append(i - 1) }
        if c < n - 1 { out.append(i + 1) }
        return out
    }

    static func regionCount(_ layout: [Int]) -> Int { (layout.max() ?? -1) + 1 }

    /// For each region, the regions it shares a border with.
    static func borders(n: Int, layout: [Int]) -> [Set<Int>] {
        var adjacent = [Set<Int>](repeating: [], count: regionCount(layout))
        for i in 0..<(n * n) {
            for j in neighbours(i, n: n) where layout[i] != layout[j] {
                adjacent[layout[i]].insert(layout[j])
            }
        }
        return adjacent
    }

    /// The cells of each region.
    static func regionCells(_ layout: [Int]) -> [[Int]] {
        var cells = [[Int]](repeating: [], count: regionCount(layout))
        for (i, k) in layout.enumerated() where k >= 0 { cells[k].append(i) }
        return cells
    }

    /// One colour per region (0 for none) from per-cell values. A region whose cells disagree
    /// takes no colour.
    static func regionColours(_ values: [Int], layout: [Int]) -> [Int] {
        regionCells(layout).map { cells in
            let found = Set(cells.map { values[$0] })
            return found.count == 1 ? found.first! : 0
        }
    }

    // MARK: Solver

    /// The colours still possible for region `k`.
    static func options(_ k: Int, colour: [Int], borders: [Set<Int>]) -> [Int] {
        (1...colours).filter { c in !borders[k].contains { colour[$0] == c } }
    }

    /// Counts colourings that keep the colours already set (0 = uncoloured), up to `limit`.
    static func countSolutions(borders: [Set<Int>], colour start: [Int], limit: Int = 2) -> Int {
        var count = 0
        var noRandom: SeededRandom? = nil
        var found: [Int] = []
        search(borders: borders, colour: start, &count, limit, &noRandom, &found)
        return count
    }

    static func randomColouring(borders: [Set<Int>], rng: inout SeededRandom) -> [Int] {
        var count = 0
        var r: SeededRandom? = rng
        var found: [Int] = []
        search(borders: borders, colour: [Int](repeating: 0, count: borders.count), &count, 1, &r, &found)
        rng = r!
        return found
    }

    private static func search(borders: [Set<Int>], colour start: [Int], _ count: inout Int, _ limit: Int,
                               _ rng: inout SeededRandom?, _ found: inout [Int]) {
        // A given colour that already matches a neighbour can't stand.
        for k in start.indices where start[k] > 0 && borders[k].contains(where: { start[$0] == start[k] }) { return }
        var colour = start
        step(borders: borders, &colour, &count, limit, &rng, &found)
    }

    private static func step(borders: [Set<Int>], _ colour: inout [Int], _ count: inout Int, _ limit: Int,
                             _ rng: inout SeededRandom?, _ found: inout [Int]) {
        if count >= limit { return }
        // The uncoloured region with the fewest options goes next.
        var best = -1
        var bestOptions: [Int] = []
        for k in colour.indices where colour[k] == 0 {
            let o = options(k, colour: colour, borders: borders)
            if best < 0 || o.count < bestOptions.count {
                best = k
                bestOptions = o
            }
        }
        if best < 0 {
            count += 1
            found = colour
            return
        }
        var order = bestOptions
        rng?.shuffle(&order)
        for c in order {
            colour[best] = c
            step(borders: borders, &colour, &count, limit, &rng, &found)
            colour[best] = 0
            if count >= limit { return }
        }
    }

    /// True when "a region whose neighbours already show three colours takes the fourth" alone
    /// colours the whole map.
    static func solvableByLogic(borders: [Set<Int>], colour start: [Int]) -> Bool {
        var colour = start
        while colour.contains(0) {
            var progressed = false
            for k in colour.indices where colour[k] == 0 {
                let o = options(k, colour: colour, borders: borders)
                if o.isEmpty { return false }
                if o.count == 1 {
                    colour[k] = o[0]
                    progressed = true
                }
            }
            if !progressed { return false }
        }
        return true
    }

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let (n, count) = shape(for: difficulty)
        var best: (layout: [Int], solution: [Int], given: [Int])?
        // A map that leaves too few regions open is dull; try a few maps and keep the first that
        // leaves at least a third open (or the most open one).
        for _ in 0..<12 {
            let layout = growRegions(n: n, count: count, rng: &rng)
            let edges = borders(n: n, layout: layout)
            let solution = randomColouring(borders: edges, rng: &rng)
            var given = solution
            for k in rng.shuffled(Array(0..<count)) {
                let saved = given[k]
                given[k] = 0
                let ok = difficulty >= .hard
                    ? countSolutions(borders: edges, colour: given) == 1
                    : solvableByLogic(borders: edges, colour: given)
                if !ok { given[k] = saved }
            }
            let open = given.filter { $0 == 0 }.count
            if best == nil || open > best!.given.filter({ $0 == 0 }).count {
                best = (layout, solution, given)
            }
            if open * 3 >= count { break }
        }
        let map = best!
        return Puzzle(
            kind: .mapColouring, difficulty: difficulty, seed: seed, size: n,
            givens: map.layout.map { map.given[$0] == 0 ? nil : map.given[$0] },
            solution: map.layout.map { map.solution[$0] },
            layout: map.layout
        )
    }

    // MARK: Rules

    /// The layout is a set of connected regions covering the grid.
    static func isWellFormedMap(n: Int, layout: [Int]) -> Bool {
        guard layout.count == n * n, layout.allSatisfy({ $0 >= 0 }) else { return false }
        for cells in regionCells(layout) {
            guard let first = cells.first else { return false }
            var seen: Set<Int> = [first]
            var queue = [first]
            while let i = queue.popLast() {
                for j in neighbours(i, n: n) where layout[j] == layout[first] && seen.insert(j).inserted { queue.append(j) }
            }
            if seen.count != cells.count { return false }
        }
        return true
    }

    static func isValidSolution(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        guard isWellFormedMap(n: n, layout: layout), s.count == n * n,
              s.allSatisfy({ (1...colours).contains($0) }) else { return false }
        let colour = regionColours(s, layout: layout)
        guard !colour.contains(0) else { return false }
        let edges = borders(n: n, layout: layout)
        return !colour.indices.contains { k in edges[k].contains { colour[$0] == colour[k] } }
    }

    /// Givens colour whole regions.
    static func givensColourWholeRegions(_ p: Puzzle) -> Bool {
        guard let layout = p.layout else { return false }
        return regionCells(layout).allSatisfy { cells in Set(cells.map { p.givens[$0] }).count == 1 }
    }

    /// Cells of regions that share a colour with a bordering region.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        guard let layout = p.layout, layout.count == n * n else { return [] }
        let cells = regionCells(layout)
        var bad = Set<Int>()
        for i in 0..<(n * n) {
            guard let v = entries[i] else { continue }
            for j in neighbours(i, n: n) where layout[j] != layout[i] && entries[j] == v {
                bad.formUnion(cells[layout[i]])
                bad.formUnion(cells[layout[j]])
            }
        }
        return bad.filter { entries[$0] != nil }
    }
}
