import Foundation

/// Watch-sized boards. Separate from the phone difficulty ladder and pack seeds.
public enum TinyPuzzle: String, CaseIterable, Codable, Sendable, Identifiable {
    case latin, binary
    public var id: String { rawValue }
    public var title: String { self == .latin ? "Latin Square" : "Binary Puzzle" }
    public var size: Int { self == .latin ? 3 : 4 }
    public var instruction: String {
        self == .latin ? "1–3 once in each row and column" : "2 suns and 2 moons per row and column; each row and column is unique"
    }
    public var kind: PuzzleKind { self == .latin ? .latinSquare : .takuzu }

    public func generate(seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size
        let solution = self == .latin
            ? Futoshiki.randomLatinSquare(n: n, rng: &rng)
            : Takuzu.randomSolution(n: n, rng: &rng)
        var givens = solution.map(Optional.some)
        let targetBlanks = self == .latin ? 5 : 9
        var blanks = 0
        func puzzle() -> Puzzle {
            Puzzle(kind: kind, difficulty: .easy, seed: seed, size: n,
                   givens: givens, solution: solution)
        }
        for index in rng.shuffled(Array(givens.indices)) {
            guard blanks < targetBlanks else { break }
            let original = givens[index]
            givens[index] = nil
            if PuzzleValidator.validate(puzzle()).isValid {
                blanks += 1
            } else {
                givens[index] = original
            }
        }
        let result = puzzle()
        precondition(blanks > 0 && PuzzleValidator.validate(result).isValid)
        return result
    }

    /// UI taps cycle visible symbols; no hidden answers or automatic completion.
    @discardableResult
    public func tap(_ index: Int, session: inout GameSession) -> Bool {
        guard session.puzzle.kind == kind, session.puzzle.size == size,
              session.entries.indices.contains(index) else { return false }
        let values: [Int?] = self == .latin ? [nil, 1, 2, 3] : [nil, 1, 0]
        return session.cycle(index, order: values)
    }
}
