import Foundation

/// A small constraint solver for Latin squares with extra rules (towers seen from the edges,
/// dots between neighbours). Each cell holds a bit mask of the numbers still possible (bit v set:
/// v fits). The extra rule is a function that narrows the masks and returns false on a
/// contradiction.
enum LatinCSP {
    typealias Rule = (inout [UInt16]) -> Bool

    static func all(_ n: Int) -> UInt16 { UInt16((1 << (n + 1)) - 2) }

    static func values(_ mask: UInt16, n: Int) -> [Int] { (1...n).filter { mask & (1 << $0) != 0 } }

    /// The rows, then the columns.
    static func lines(_ n: Int) -> [[Int]] {
        (0..<n).map { r in (0..<n).map { r * n + $0 } } + (0..<n).map { c in (0..<n).map { $0 * n + c } }
    }

    /// Masks from a grid (0 = empty): placed numbers are fixed, the rest open.
    static func masks(n: Int, grid: [Int]) -> [UInt16] {
        grid.map { $0 > 0 ? UInt16(1) << $0 : all(n) }
    }

    /// One round of naked and hidden singles in every unit (rows and columns unless given). False
    /// on a contradiction.
    static func latinRound(_ c: inout [UInt16], n: Int, units: [[Int]]? = nil) -> Bool {
        for line in units ?? lines(n) {
            for i in line where c[i].nonzeroBitCount == 1 {
                for j in line where j != i { c[j] &= ~c[i] }
            }
            for v in 1...n {
                let bit = UInt16(1) << v
                let places = line.filter { c[$0] & bit != 0 }
                if places.isEmpty { return false }
                if places.count == 1 { c[places[0]] &= bit }
            }
        }
        return !c.contains(0)
    }

    /// Singles and the extra rule, until nothing changes. False on a contradiction.
    static func propagate(_ c: inout [UInt16], n: Int, units: [[Int]]? = nil, rule: Rule) -> Bool {
        while true {
            let before = c
            guard latinRound(&c, n: n, units: units), rule(&c), !c.contains(0) else { return false }
            if c == before { return true }
        }
    }

    /// True when singles and the extra rule alone fill the grid.
    static func solvableByLogic(n: Int, grid: [Int], units: [[Int]]? = nil, rule: Rule, check: ([Int]) -> Bool) -> Bool {
        var c = masks(n: n, grid: grid)
        guard propagate(&c, n: n, units: units, rule: rule), c.allSatisfy({ $0.nonzeroBitCount == 1 }) else { return false }
        return check(c.map { $0.trailingZeroBitCount })
    }

    /// Counts the grids that fit, up to `limit`. `check` confirms a full grid obeys every rule.
    static func countSolutions(n: Int, grid: [Int], units: [[Int]]? = nil, rule: Rule, check: ([Int]) -> Bool,
                               limit: Int = 2) -> Int {
        var count = 0
        var found: [Int] = []
        var noRandom: SeededRandom? = nil
        var nodes = Int.max
        search(masks(n: n, grid: grid), n: n, units: units ?? lines(n), rule: rule, check: check, limit: limit,
               count: &count, found: &found, rng: &noRandom, nodes: &nodes)
        return count
    }

    /// A random grid that fits, drawn with `rng`, or nil if none turns up within `effort` search
    /// steps (a layout with no answer is then given up on quickly).
    static func randomSolution(n: Int, grid: [Int], units: [[Int]]? = nil, rule: Rule, check: ([Int]) -> Bool,
                               rng: inout SeededRandom, effort: Int = 20_000) -> [Int]? {
        var count = 0
        var found: [Int] = []
        var r: SeededRandom? = rng
        var nodes = effort
        search(masks(n: n, grid: grid), n: n, units: units ?? lines(n), rule: rule, check: check, limit: 1,
               count: &count, found: &found, rng: &r, nodes: &nodes)
        rng = r!
        return count > 0 ? found : nil
    }

    private static func search(_ c: [UInt16], n: Int, units: [[Int]], rule: Rule, check: ([Int]) -> Bool,
                               limit: Int, count: inout Int, found: inout [Int], rng: inout SeededRandom?,
                               nodes: inout Int) {
        if count >= limit || nodes <= 0 { return }
        nodes -= 1
        var work = c
        guard propagate(&work, n: n, units: units, rule: rule) else { return }
        guard let cell = work.indices.filter({ work[$0].nonzeroBitCount > 1 })
            .min(by: { (work[$0].nonzeroBitCount, $0) < (work[$1].nonzeroBitCount, $1) }) else {
            let grid = work.map { $0.trailingZeroBitCount }
            if check(grid) {
                count += 1
                found = grid
            }
            return
        }
        var options = values(work[cell], n: n)
        rng?.shuffle(&options)
        for v in options {
            var next = work
            next[cell] = UInt16(1) << v
            search(next, n: n, units: units, rule: rule, check: check, limit: limit, count: &count, found: &found,
                   rng: &rng, nodes: &nodes)
            if count >= limit || nodes <= 0 { return }
        }
    }

    /// Takes givens away from a full solution while `keeps` still holds, in a random order.
    static func thin(_ solution: [Int], rng: inout SeededRandom, keeps: ([Int]) -> Bool) -> [Int] {
        var grid = solution
        for i in rng.shuffled(Array(grid.indices)) {
            let saved = grid[i]
            grid[i] = 0
            if !keeps(grid) { grid[i] = saved }
        }
        return grid
    }

    /// Repeated numbers in a row or column.
    static func repeats(n: Int, _ entries: [Int?]) -> Set<Int> {
        Futoshiki.conflicts(n: n, entries, inequalities: [])
    }

    static func isLatin(n: Int, _ s: [Int]) -> Bool {
        s.count == n * n && Futoshiki.isValidSolution(n: n, s, inequalities: [])
    }
}

/// Skyscrapers: a Latin square of tower heights 1…n. A clue at the end of a row or column says
/// how many towers can be seen from there, taller ones hiding shorter ones behind them.
///
/// Clues: `rowClues[r] = [left, right]` and `columnClues[c] = [top, bottom]`; 0 means no clue.
enum Skyscrapers {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 4
        case .medium: 5
        case .hard: 6
        case .expert: 7
        }
    }

    /// How many towers can be seen looking along `heights` from its start.
    static func visible(_ heights: [Int]) -> Int {
        var tallest = 0, seen = 0
        for h in heights where h > tallest {
            tallest = h
            seen += 1
        }
        return seen
    }

    /// Every line with its two clues: (cells from the start, clue at the start, clue at the end).
    static func cluedLines(n: Int, rows: [[Int]], cols: [[Int]]) -> [(cells: [Int], front: Int, back: Int)] {
        var out: [(cells: [Int], front: Int, back: Int)] = []
        for r in 0..<n where rows.indices.contains(r) && rows[r].count == 2 {
            out.append(((0..<n).map { r * n + $0 }, rows[r][0], rows[r][1]))
        }
        for c in 0..<n where cols.indices.contains(c) && cols[c].count == 2 {
            out.append(((0..<n).map { $0 * n + c }, cols[c][0], cols[c][1]))
        }
        return out.filter { $0.front > 0 || $0.back > 0 }
    }

    /// The clue rule: in each clued line, keep only the numbers that some arrangement of the
    /// line (allowed by the masks and both clues) puts there.
    static func rule(n: Int, rows: [[Int]], cols: [[Int]]) -> LatinCSP.Rule {
        let lines = cluedLines(n: n, rows: rows, cols: cols)
        return { c in
            for line in lines {
                let options = line.cells.map { c[$0] }
                var seen = [UInt16](repeating: 0, count: n)
                var order = [Int](repeating: 0, count: n)
                var used: UInt16 = 0
                func place(_ k: Int) {
                    if k == n {
                        if (line.front == 0 || visible(order) == line.front)
                            && (line.back == 0 || visible(order.reversed()) == line.back) {
                            for (i, v) in order.enumerated() { seen[i] |= UInt16(1) << v }
                        }
                        return
                    }
                    for v in 1...n where options[k] & (1 << v) != 0 && used & (1 << v) == 0 {
                        order[k] = v
                        used |= 1 << v
                        place(k + 1)
                        used &= ~(1 << v)
                    }
                }
                place(0)
                for (i, cell) in line.cells.enumerated() {
                    c[cell] &= seen[i]
                    if c[cell] == 0 { return false }
                }
            }
            return true
        }
    }

    static func clues(n: Int, solution s: [Int]) -> (rows: [[Int]], cols: [[Int]]) {
        let rows = (0..<n).map { r -> [Int] in
            let line = (0..<n).map { s[r * n + $0] }
            return [visible(line), visible(line.reversed())]
        }
        let cols = (0..<n).map { c -> [Int] in
            let line = (0..<n).map { s[$0 * n + c] }
            return [visible(line), visible(line.reversed())]
        }
        return (rows, cols)
    }

    static func cluesHold(n: Int, _ s: [Int], rows: [[Int]], cols: [[Int]]) -> Bool {
        cluedLines(n: n, rows: rows, cols: cols).allSatisfy { line in
            let h = line.cells.map { s[$0] }
            return (line.front == 0 || visible(h) == line.front) && (line.back == 0 || visible(h.reversed()) == line.back)
        }
    }

    static func isValidSolution(n: Int, _ s: [Int], rows: [[Int]], cols: [[Int]]) -> Bool {
        LatinCSP.isLatin(n: n, s) && cluesHold(n: n, s, rows: rows, cols: cols)
    }

    static func countSolutions(n: Int, grid: [Int], rows: [[Int]], cols: [[Int]], limit: Int = 2) -> Int {
        LatinCSP.countSolutions(n: n, grid: grid, rule: rule(n: n, rows: rows, cols: cols),
                                check: { cluesHold(n: n, $0, rows: rows, cols: cols) && LatinCSP.isLatin(n: n, $0) }, limit: limit)
    }

    static func solvableByLogic(n: Int, grid: [Int], rows: [[Int]], cols: [[Int]]) -> Bool {
        LatinCSP.solvableByLogic(n: n, grid: grid, rule: rule(n: n, rows: rows, cols: cols),
                                 check: { cluesHold(n: n, $0, rows: rows, cols: cols) && LatinCSP.isLatin(n: n, $0) })
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = Futoshiki.randomLatinSquare(n: n, rng: &rng)
        var (rows, cols) = clues(n: n, solution: solution)
        func ok(_ grid: [Int], _ rows: [[Int]], _ cols: [[Int]]) -> Bool {
            difficulty >= .hard
                ? countSolutions(n: n, grid: grid, rows: rows, cols: cols) == 1
                : solvableByLogic(n: n, grid: grid, rows: rows, cols: cols)
        }
        // Start from every clue and no numbers, adding numbers only if the clues alone don't
        // decide the grid.
        var grid = [Int](repeating: 0, count: n * n)
        for i in rng.shuffled(Array(0..<(n * n))) where !ok(grid, rows, cols) { grid[i] = solution[i] }
        // Then take clues away, then numbers, while the grid stays decided.
        for k in rng.shuffled(Array(0..<(4 * n))) {
            let side = k / n, line = k % n
            let saved: Int
            switch side {
            case 0: saved = rows[line][0]; rows[line][0] = 0
            case 1: saved = rows[line][1]; rows[line][1] = 0
            case 2: saved = cols[line][0]; cols[line][0] = 0
            default: saved = cols[line][1]; cols[line][1] = 0
            }
            if !ok(grid, rows, cols) {
                switch side {
                case 0: rows[line][0] = saved
                case 1: rows[line][1] = saved
                case 2: cols[line][0] = saved
                default: cols[line][1] = saved
                }
            }
        }
        let finalRows = rows, finalCols = cols
        grid = LatinCSP.thin(grid, rng: &rng) { ok($0, finalRows, finalCols) }
        return Puzzle(kind: .skyscrapers, difficulty: difficulty, seed: seed, size: n,
                      givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution,
                      rowClues: rows, columnClues: cols)
    }

    /// Repeats, and full lines whose towers don't match a clue.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var bad = LatinCSP.repeats(n: n, entries)
        for line in cluedLines(n: n, rows: p.rowClues, cols: p.columnClues) {
            let h = line.cells.compactMap { entries[$0] }
            guard h.count == n else { continue }
            if (line.front > 0 && visible(h) != line.front) || (line.back > 0 && visible(h.reversed()) != line.back) {
                bad.formUnion(line.cells)
            }
        }
        return bad
    }
}

/// Dots (also known as Kropki): a Latin square with dots between neighbouring cells. A white dot
/// joins two consecutive numbers, a black dot a number and its double. Every dot is shown, so
/// neighbours without a dot are neither. 1 and 2 are both, and always get a white dot.
///
/// `Puzzle.layout[i]` = the dot to the right of cell i + 3 × the dot below it, with 0 for none,
/// 1 for white and 2 for black.
enum Kropki {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 4
        case .medium: 5
        case .hard: 6
        case .expert: 7
        }
    }

    static func dot(_ a: Int, _ b: Int) -> Int {
        if abs(a - b) == 1 { return 1 }
        if a == 2 * b || b == 2 * a { return 2 }
        return 0
    }

    /// Every neighbouring pair (left/top cell, right/bottom cell, dot).
    static func pairs(n: Int, layout: [Int]) -> [(a: Int, b: Int, dot: Int)] {
        var out: [(a: Int, b: Int, dot: Int)] = []
        for i in 0..<(n * n) where layout.indices.contains(i) {
            if i % n < n - 1 { out.append((i, i + 1, layout[i] % 3)) }
            if i / n < n - 1 { out.append((i, i + n, layout[i] / 3)) }
        }
        return out
    }

    static func layout(n: Int, solution s: [Int]) -> [Int] {
        (0..<(n * n)).map { i in
            let right = i % n < n - 1 ? dot(s[i], s[i + 1]) : 0
            let below = i / n < n - 1 ? dot(s[i], s[i + n]) : 0
            return right + 3 * below
        }
    }

    /// The dot rule: a number stays possible only if the neighbour has a number that makes the
    /// right dot (or no dot) with it.
    static func rule(n: Int, layout: [Int]) -> LatinCSP.Rule {
        let all = pairs(n: n, layout: layout)
        return { c in
            for pair in all {
                let va = LatinCSP.values(c[pair.a], n: n), vb = LatinCSP.values(c[pair.b], n: n)
                var keepA: UInt16 = 0, keepB: UInt16 = 0
                for x in va {
                    for y in vb where x != y && dot(x, y) == pair.dot {
                        keepA |= 1 << x
                        keepB |= 1 << y
                    }
                }
                c[pair.a] &= keepA
                c[pair.b] &= keepB
                if c[pair.a] == 0 || c[pair.b] == 0 { return false }
            }
            return true
        }
    }

    static func dotsHold(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        pairs(n: n, layout: layout).allSatisfy { dot(s[$0.a], s[$0.b]) == $0.dot }
    }

    static func isValidSolution(n: Int, _ s: [Int], layout: [Int]) -> Bool {
        layout.count == n * n && LatinCSP.isLatin(n: n, s) && dotsHold(n: n, s, layout: layout)
    }

    static func countSolutions(n: Int, grid: [Int], layout: [Int], limit: Int = 2) -> Int {
        LatinCSP.countSolutions(n: n, grid: grid, rule: rule(n: n, layout: layout),
                                check: { dotsHold(n: n, $0, layout: layout) && LatinCSP.isLatin(n: n, $0) }, limit: limit)
    }

    static func solvableByLogic(n: Int, grid: [Int], layout: [Int]) -> Bool {
        LatinCSP.solvableByLogic(n: n, grid: grid, rule: rule(n: n, layout: layout),
                                 check: { dotsHold(n: n, $0, layout: layout) && LatinCSP.isLatin(n: n, $0) })
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = Futoshiki.randomLatinSquare(n: n, rng: &rng)
        let dots = layout(n: n, solution: solution)
        func ok(_ grid: [Int]) -> Bool {
            difficulty >= .hard
                ? countSolutions(n: n, grid: grid, layout: dots) == 1
                : solvableByLogic(n: n, grid: grid, layout: dots)
        }
        // Add numbers until the dots and numbers decide the grid, then take away what isn't needed.
        var grid = [Int](repeating: 0, count: n * n)
        for i in rng.shuffled(Array(0..<(n * n))) where !ok(grid) { grid[i] = solution[i] }
        grid = LatinCSP.thin(grid, rng: &rng) { ok($0) }
        return Puzzle(kind: .kropki, difficulty: difficulty, seed: seed, size: n,
                      givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution, layout: dots)
    }

    /// Repeats, and filled neighbours that break their dot.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size
        var bad = LatinCSP.repeats(n: n, entries)
        for pair in pairs(n: n, layout: p.layout ?? []) {
            guard let x = entries[pair.a], let y = entries[pair.b] else { continue }
            if dot(x, y) != pair.dot { bad.formUnion([pair.a, pair.b]) }
        }
        return bad
    }
}
