import Foundation

/// Lone Numbers: a grid full of numbers. Shade cells so that no number appears twice in any row
/// or column among the unshaded cells. Shaded cells never touch side by side, and the unshaded
/// cells stay joined in one piece.
///
/// `Puzzle.layout` holds the numbers. Nothing is given: 1 is shaded, 0 is kept (circled).
enum LoneNumbers {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .easy: 5
        case .medium: 6
        case .hard: 8
        }
    }

    enum Reason: Equatable {
        /// A shaded neighbour: shaded cells never touch.
        case besideShaded(cell: Int)
        /// The same number is already kept elsewhere in the line.
        case keptTwin(cell: Int)
        /// Two equal neighbours in the line: one of them is shaded, so this third copy must go.
        case pairInLine(a: Int, b: Int)
        /// Between two equal numbers: one of them is shaded, so this cell stays.
        case sandwich(a: Int, b: Int)
        /// No copy of this number is left in its row or column.
        case alone
        /// Shading this cell would cut the unshaded cells apart.
        case keepsJoined
    }

    struct Deduction: Equatable {
        let cell: Int
        let shaded: Bool
        let reason: Reason
    }

    enum Step: Equatable {
        case deduce(Deduction)
        case contradiction
    }

    static func neighbours(_ i: Int, n: Int) -> [Int] { MapColouring.neighbours(i, n: n) }

    /// Whether the cells not shaded (other than `without`) form one piece.
    static func joined(n: Int, _ st: [Int], without: Int? = nil) -> Bool {
        let cells = st.indices.filter { st[$0] != 1 && $0 != without }
        guard let first = cells.first else { return true }
        var seen: Set<Int> = [first]
        var stack = [first]
        while let i = stack.popLast() {
            for j in neighbours(i, n: n) where st[j] != 1 && j != without && seen.insert(j).inserted { stack.append(j) }
        }
        return seen.count == cells.count
    }

    /// State per cell: -1 undecided, 1 shaded, 0 kept.
    static func next(n: Int, numbers g: [Int], _ st: [Int]) -> Step? {
        let lines = LatinCSP.lines(n)
        for i in st.indices where st[i] == 1 {
            for j in neighbours(i, n: n) {
                if st[j] == 1 { return .contradiction }
                if st[j] == -1 { return .deduce(Deduction(cell: j, shaded: false, reason: .besideShaded(cell: i))) }
            }
        }
        for line in lines {
            for i in line where st[i] == 0 {
                for j in line where j != i && g[j] == g[i] {
                    if st[j] == 0 { return .contradiction }
                    if st[j] == -1 { return .deduce(Deduction(cell: j, shaded: true, reason: .keptTwin(cell: i))) }
                }
            }
        }
        for line in lines {
            for k in 0..<(line.count - 1) {
                let a = line[k], b = line[k + 1]
                guard g[a] == g[b] else { continue }
                if let j = line.first(where: { $0 != a && $0 != b && g[$0] == g[a] && st[$0] == -1 }) {
                    return .deduce(Deduction(cell: j, shaded: true, reason: .pairInLine(a: a, b: b)))
                }
            }
            for k in 0..<max(0, line.count - 2) {
                let a = line[k], m = line[k + 1], b = line[k + 2]
                if g[a] == g[b] && st[m] == -1 { return .deduce(Deduction(cell: m, shaded: false, reason: .sandwich(a: a, b: b))) }
            }
        }
        for i in st.indices where st[i] == -1 {
            let twin = lines.contains { line in line.contains(i) && line.contains { $0 != i && g[$0] == g[i] && st[$0] != 1 } }
            if !twin { return .deduce(Deduction(cell: i, shaded: false, reason: .alone)) }
        }
        if !joined(n: n, st) { return .contradiction }
        for i in st.indices where st[i] == -1 && !joined(n: n, st, without: i) {
            return .deduce(Deduction(cell: i, shaded: false, reason: .keepsJoined))
        }
        return nil
    }

    static func propagate(n: Int, numbers: [Int], _ st: inout [Int]) -> Bool {
        while let step = next(n: n, numbers: numbers, st) {
            switch step {
            case .contradiction: return false
            case .deduce(let d): st[d.cell] = d.shaded ? 1 : 0
            }
        }
        return true
    }

    static func solvableByLogic(n: Int, numbers: [Int]) -> Bool {
        var st = [Int](repeating: -1, count: n * n)
        return propagate(n: n, numbers: numbers, &st) && !st.contains(-1)
    }

    static func countSolutions(n: Int, numbers: [Int], limit: Int = 2) -> Int {
        var count = 0
        func search(_ start: [Int]) {
            guard count < limit else { return }
            var st = start
            guard propagate(n: n, numbers: numbers, &st) else { return }
            guard let i = st.firstIndex(of: -1) else {
                count += 1
                return
            }
            for v in [1, 0] {
                var trial = st
                trial[i] = v
                search(trial)
            }
        }
        search([Int](repeating: -1, count: n * n))
        return count
    }

    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let lines = LatinCSP.lines(n)
        while true {
            guard let latin = LatinCSP.randomSolution(n: n, grid: [Int](repeating: 0, count: n * n), rule: { _ in true },
                                                      check: { LatinCSP.isLatin(n: n, $0) }, rng: &rng) else { continue }
            // Shade about three cells in ten: never side by side, never cutting the rest apart.
            var shade = [Int](repeating: 0, count: n * n)
            var count = 0
            for i in rng.shuffled(Array(0..<(n * n))) where count < n * n * 3 / 10 {
                guard !neighbours(i, n: n).contains(where: { shade[$0] == 1 }) else { continue }
                shade[i] = 1
                if joined(n: n, shade) { count += 1 } else { shade[i] = 0 }
            }
            // Each shaded cell copies a kept number from its row or column, so it has to go.
            var numbers = latin
            for i in shade.indices where shade[i] == 1 {
                let r = i / n, c = i % n
                let kept = (lines[r] + lines[n + c]).filter { shade[$0] == 0 }.map { latin[$0] }
                numbers[i] = kept[rng.int(below: kept.count)]
            }
            let ok = difficulty == .hard ? countSolutions(n: n, numbers: numbers) == 1 : solvableByLogic(n: n, numbers: numbers)
            guard ok else { continue }
            return Puzzle(kind: .loneNumbers, difficulty: difficulty, seed: seed, size: n,
                          givens: [Int?](repeating: nil, count: n * n), solution: shade, layout: numbers)
        }
    }

    static func isValidSolution(n: Int, _ s: [Int], numbers: [Int]) -> Bool {
        guard s.count == n * n, numbers.count == n * n, s.allSatisfy({ $0 == 0 || $0 == 1 }),
              numbers.allSatisfy({ (1...n).contains($0) }) else { return false }
        for i in s.indices where s[i] == 1 && neighbours(i, n: n).contains(where: { s[$0] == 1 }) { return false }
        for line in LatinCSP.lines(n) {
            let kept = line.filter { s[$0] == 0 }.map { numbers[$0] }
            if Set(kept).count != kept.count { return false }
        }
        return joined(n: n, s)
    }

    /// Shaded cells side by side, and kept cells that repeat a number in their line.
    static func conflicts(in p: Puzzle, entries: [Int?]) -> Set<Int> {
        let n = p.size, g = p.layout ?? []
        guard g.count == p.cellCount else { return [] }
        var bad = Set<Int>()
        for i in entries.indices where entries[i] == 1 {
            for j in neighbours(i, n: n) where entries[j] == 1 { bad.formUnion([i, j]) }
        }
        for line in LatinCSP.lines(n) {
            for i in line where entries[i] == 0 {
                for j in line where j != i && entries[j] == 0 && g[j] == g[i] { bad.formUnion([i, j]) }
            }
        }
        return bad
    }

    static func state(_ s: GameSession) -> [Int] { s.entries.map { $0 ?? -1 } }
}
