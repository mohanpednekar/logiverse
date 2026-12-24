import Foundation

/// Watch-sized boards. Separate from the phone difficulty ladder and pack seeds.
public enum TinyPuzzle: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case latin, binary, magic, queens
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .latin: "Latin Square"
        case .binary: "Binary Puzzle"
        case .magic: "Magic Square"
        // The n-queens problem on five squares. Never the bare word "Queens" (see the clearance doc).
        case .queens: "Five Queens"
        }
    }
    public var size: Int {
        switch self {
        case .latin, .magic: 3
        case .binary: 4
        case .queens: 5
        }
    }
    public var instruction: String {
        switch self {
        case .latin: "1–3 once in each row and column"
        case .binary: "2 suns and 2 moons per row and column; each row and column is unique"
        case .magic: "1–9 once each; every row, column and diagonal adds up to 15"
        case .queens: "One queen in each row and column, and no two queens on a diagonal"
        }
    }
    public var kind: PuzzleKind {
        switch self {
        case .latin: .latinSquare
        case .binary: .takuzu
        case .magic: .magicSquare
        case .queens: .queens
        }
    }

    /// What a tap cycles through and the Crown steps over, starting from empty.
    /// Queens put a queen first, then a cross (a note that a square holds none).
    public var symbols: [Int?] {
        switch self {
        case .latin: [nil, 1, 2, 3]
        case .binary: [nil, 1, 0]
        case .magic: [nil] + (1...9).map(Optional.some)
        case .queens: [nil, 1, 0]
        }
    }

    /// How far along a game is, as the Watch shows it: queens placed for the queens board,
    /// filled squares otherwise.
    public func progress(_ session: GameSession) -> (done: Int, total: Int) {
        if self == .queens {
            return (session.entries.filter { $0 == 1 }.count, size)
        }
        return (session.entries.compactMap { $0 }.count, session.puzzle.cellCount)
    }

    public func generate(seed: UInt64) -> Puzzle {
        switch self {
        case .magic:
            let puzzle = MagicSquare.generate(difficulty: .easy, seed: seed, size: size)
            precondition(PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .queens:
            let puzzle = Queens.generate(difficulty: .easy, seed: seed, size: size)
            precondition(PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .latin, .binary:
            return generateSmallGrid(seed: seed)
        }
    }

    private func generateSmallGrid(seed: UInt64) -> Puzzle {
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
        return session.cycle(index, order: symbols)
    }
}
