import Foundation

/// Classic 9×9 Sudoku. Internally `0` marks an empty cell.
enum Sudoku {
    static let size = 9
    static let all: UInt16 = 0b11_1111_1110  // bits 1...9

    @inline(__always) static func box(_ r: Int, _ c: Int) -> Int { (r / 3) * 3 + c / 3 }

    // MARK: Counting solver

    /// Counts solutions, stopping once `limit` is reached.
    static func countSolutions(_ grid: [Int], limit: Int = 2) -> Int {
        var rows = [UInt16](repeating: 0, count: 9)
        var cols = rows, boxes = rows
        for i in 0..<81 where grid[i] != 0 {
            let bit = UInt16(1) << grid[i]
            let r = i / 9, c = i % 9, b = box(r, c)
            if rows[r] & bit != 0 || cols[c] & bit != 0 || boxes[b] & bit != 0 { return 0 }
            rows[r] |= bit; cols[c] |= bit; boxes[b] |= bit
        }
        var g = grid
        var count = 0
        var noRandom: SeededRandom? = nil
        search(&g, &rows, &cols, &boxes, &count, limit, &noRandom)
        return count
    }

    /// Produces a uniformly-shuffled complete grid.
    static func randomSolution(rng: inout SeededRandom) -> [Int] {
        var g = [Int](repeating: 0, count: 81)
        var rows = [UInt16](repeating: 0, count: 9)
        var cols = rows, boxes = rows
        var count = 0
        var r: SeededRandom? = rng
        search(&g, &rows, &cols, &boxes, &count, 1, &r)
        rng = r!
        return g
    }

    private static func search(
        _ g: inout [Int], _ rows: inout [UInt16], _ cols: inout [UInt16], _ boxes: inout [UInt16],
        _ count: inout Int, _ limit: Int, _ rng: inout SeededRandom?
    ) {
        // Minimum-remaining-values cell selection.
        var best = -1
        var bestMask: UInt16 = 0
        var bestCount = 10
        for i in 0..<81 where g[i] == 0 {
            let r = i / 9, c = i % 9
            let mask = all & ~(rows[r] | cols[c] | boxes[box(r, c)])
            let n = mask.nonzeroBitCount
            if n < bestCount {
                best = i; bestMask = mask; bestCount = n
                if n <= 1 { break }
            }
        }
        if best == -1 {
            count += 1
            return
        }
        if bestCount == 0 { return }
        var digits = (1...9).filter { bestMask & (UInt16(1) << $0) != 0 }
        rng?.shuffle(&digits)
        let r = best / 9, c = best % 9, b = box(r, c)
        for d in digits {
            let bit = UInt16(1) << d
            g[best] = d
            rows[r] |= bit; cols[c] |= bit; boxes[b] |= bit
            search(&g, &rows, &cols, &boxes, &count, limit, &rng)
            if count >= limit { return }
            rows[r] &= ~bit; cols[c] &= ~bit; boxes[b] &= ~bit
            g[best] = 0
        }
    }

    // MARK: Human-style grading

    /// True when the puzzle can be finished using only naked and hidden singles,
    /// the techniques a beginner uses. Guarantees no guessing is required.
    static func solvableWithSingles(_ grid: [Int]) -> Bool {
        var g = grid
        var progress = true
        while progress {
            progress = false
            var candidates = [UInt16](repeating: 0, count: 81)
            var rows = [UInt16](repeating: 0, count: 9)
            var cols = rows, boxes = rows
            for i in 0..<81 where g[i] != 0 {
                let bit = UInt16(1) << g[i]
                rows[i / 9] |= bit; cols[i % 9] |= bit; boxes[box(i / 9, i % 9)] |= bit
            }
            var empty = 0
            for i in 0..<81 where g[i] == 0 {
                empty += 1
                let r = i / 9, c = i % 9
                candidates[i] = all & ~(rows[r] | cols[c] | boxes[box(r, c)])
                if candidates[i] == 0 { return false }
                if candidates[i].nonzeroBitCount == 1 {
                    g[i] = candidates[i].trailingZeroBitCount
                    progress = true
                }
            }
            if empty == 0 { return true }
            if progress { continue }
            // Hidden singles.
            for unit in units {
                for d in 1...9 {
                    let bit = UInt16(1) << d
                    var spot = -1, n = 0
                    for i in unit where g[i] == 0 && candidates[i] & bit != 0 {
                        spot = i; n += 1
                    }
                    if n == 1, unit.allSatisfy({ g[$0] != d }) {
                        g[spot] = d
                        progress = true
                    }
                }
                if progress { break }
            }
        }
        return !g.contains(0)
    }

    static let units: [[Int]] = {
        var u: [[Int]] = []
        for r in 0..<9 { u.append((0..<9).map { r * 9 + $0 }) }
        for c in 0..<9 { u.append((0..<9).map { $0 * 9 + c }) }
        for b in 0..<9 {
            let r0 = (b / 3) * 3, c0 = (b % 3) * 3
            u.append((0..<9).map { (r0 + $0 / 3) * 9 + c0 + $0 % 3 })
        }
        return u
    }()

    // MARK: Generation

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        guard difficulty == .expert else { return generate(difficulty: difficulty, seed: seed, attempt: seed) }
        // Expert: as few clues as uniqueness allows, and never solvable by singles alone.
        var attempt = seed
        for _ in 0..<8 {
            let p = generate(difficulty: .expert, seed: seed, attempt: attempt)
            if !solvableWithSingles(p.givens.map { $0 ?? 0 }) { return p }
            attempt = Seeds.combine(attempt, 0xE4)
        }
        return generate(difficulty: .expert, seed: seed, attempt: attempt)
    }

    private static func generate(difficulty: Difficulty, seed: UInt64, attempt: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: attempt)
        let solution = randomSolution(rng: &rng)
        let target: Int
        let needsSingles: Bool
        switch difficulty {
        case .beginner, .easy: target = 40; needsSingles = true
        case .medium: target = 31; needsSingles = true
        case .hard: target = 24; needsSingles = false
        case .expert: target = 0; needsSingles = false
        }

        var grid = solution
        var givens = 81
        for i in rng.shuffled(Array(0..<81)) {
            if givens <= target { break }
            let saved = grid[i]
            grid[i] = 0
            let ok = countSolutions(grid) == 1 && (!needsSingles || solvableWithSingles(grid))
            if ok { givens -= 1 } else { grid[i] = saved }
        }

        return Puzzle(
            kind: .sudoku, difficulty: difficulty, seed: seed, size: 9,
            givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution
        )
    }

    // MARK: Rules

    static func isValidSolution(_ s: [Int]) -> Bool {
        guard s.count == 81, s.allSatisfy({ (1...9).contains($0) }) else { return false }
        return units.allSatisfy { Set($0.map { s[$0] }).count == 9 }
    }

    static func conflicts(_ entries: [Int?]) -> Set<Int> {
        var bad = Set<Int>()
        for unit in units {
            var seen: [Int: [Int]] = [:]
            for i in unit { if let v = entries[i] { seen[v, default: []].append(i) } }
            for cells in seen.values where cells.count > 1 { bad.formUnion(cells) }
        }
        return bad
    }
}
