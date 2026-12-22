import Foundation

/// Latin squares: an N×N grid where every number from 1 to N appears once in each row and
/// column. Futoshiki is a Latin square with inequality signs added, so this type reuses its
/// solver, logic grader and rules with no signs at all. Internally `0` marks an empty cell.
enum LatinSquare {
    static func size(for difficulty: Difficulty) -> Int {
        switch difficulty {
        case .beginner, .easy: 5
        case .medium: 6
        case .hard: 7
        case .expert: 8
        }
    }

    /// Every difficulty is solvable with naked and hidden singles; hard grids are larger and
    /// stripped as far as that logic allows. Proving uniqueness of a sparse 7×7 square by
    /// search alone would be slow on a phone, and singles keep it fair without guessing.
    static func generate(difficulty: Difficulty, seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size(for: difficulty)
        let solution = Futoshiki.randomLatinSquare(n: n, rng: &rng)

        let keepFraction: Double
        switch difficulty {
        case .beginner, .easy: keepFraction = 0.5
        case .medium: keepFraction = 0.36
        case .hard, .expert: keepFraction = 0
        }
        let target = Int(Double(n * n) * keepFraction)

        var grid = solution
        var givens = n * n
        for i in rng.shuffled(Array(0..<(n * n))) {
            if givens <= target { break }
            let saved = grid[i]
            grid[i] = 0
            if Futoshiki.solvableByLogic(n: n, grid: grid, inequalities: []) {
                givens -= 1
            } else {
                grid[i] = saved
            }
        }

        return Puzzle(
            kind: .latinSquare, difficulty: difficulty, seed: seed, size: n,
            givens: grid.map { $0 == 0 ? nil : $0 }, solution: solution
        )
    }
}
