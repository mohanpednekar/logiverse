import Foundation

/// The kinds of puzzle the universe contains. Raw values are stable identifiers
/// shared with the Android port and persisted in save data; never rename them.
public enum PuzzleKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case sudoku
    case futoshiki
    case takuzu
    case nonogram

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sudoku: "Sudoku"
        case .futoshiki: "Futoshiki"
        case .takuzu: "Takuzu"
        case .nonogram: "Nonogram"
        }
    }

    public var tagline: String {
        switch self {
        case .sudoku: "Fill every row, column and box with 1–9."
        case .futoshiki: "A Latin square bound by greater-than signs."
        case .takuzu: "Balance suns and moons. No three in a row."
        case .nonogram: "Paint the hidden picture from the number clues."
        }
    }

    public var rules: [String] {
        switch self {
        case .sudoku:
            [
                "Place a digit from 1 to 9 in every empty cell.",
                "Each row, column and 3×3 box contains every digit exactly once.",
            ]
        case .futoshiki:
            [
                "Place a number from 1 to N in every cell (N is the grid size).",
                "Each row and column contains every number exactly once.",
                "Respect every ‹ and › sign between neighbouring cells.",
            ]
        case .takuzu:
            [
                "Fill every cell with a sun or a moon.",
                "No more than two of the same symbol may sit next to each other in a row or column.",
                "Each row and column holds equally many suns and moons.",
                "No two rows, and no two columns, are identical.",
            ]
        case .nonogram:
            [
                "The numbers beside each row and above each column give the lengths of the filled runs, in order.",
                "Runs are separated by at least one empty cell.",
                "Tap to fill a cell; switch to ✕ mode to mark cells you know are empty.",
            ]
        }
    }
}

public enum Difficulty: String, Codable, CaseIterable, Sendable, Identifiable, Comparable {
    case easy
    case medium
    case hard

    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }

    private var order: Int {
        switch self {
        case .easy: 0
        case .medium: 1
        case .hard: 2
        }
    }

    public static func < (lhs: Difficulty, rhs: Difficulty) -> Bool { lhs.order < rhs.order }
}

/// A strict inequality between two orthogonally adjacent cells: `cells[less] < cells[greater]`.
public struct Inequality: Codable, Hashable, Sendable {
    public let less: Int
    public let greater: Int

    public init(less: Int, greater: Int) {
        self.less = less
        self.greater = greater
    }
}

/// A fully specified, validated puzzle. Cells are stored row-major.
///
/// Value conventions per kind:
/// - sudoku / futoshiki: 1...size
/// - takuzu: 0 (moon) or 1 (sun)
/// - nonogram: 0 (empty) or 1 (filled)
public struct Puzzle: Codable, Hashable, Sendable, Identifiable {
    public let kind: PuzzleKind
    public let difficulty: Difficulty
    public let seed: UInt64
    public let size: Int
    /// Pre-filled cells; `nil` means the player must fill it.
    public let givens: [Int?]
    /// The unique solution.
    public let solution: [Int]
    /// Futoshiki only.
    public let inequalities: [Inequality]
    /// Nonogram only.
    public let rowClues: [[Int]]
    public let columnClues: [[Int]]

    public var id: String { "\(kind.rawValue)-\(difficulty.rawValue)-\(seed)" }
    public var cellCount: Int { size * size }

    public init(
        kind: PuzzleKind,
        difficulty: Difficulty,
        seed: UInt64,
        size: Int,
        givens: [Int?],
        solution: [Int],
        inequalities: [Inequality] = [],
        rowClues: [[Int]] = [],
        columnClues: [[Int]] = []
    ) {
        self.kind = kind
        self.difficulty = difficulty
        self.seed = seed
        self.size = size
        self.givens = givens
        self.solution = solution
        self.inequalities = inequalities
        self.rowClues = rowClues
        self.columnClues = columnClues
    }

    /// The values a player can enter into a cell.
    public var symbols: [Int] {
        switch kind {
        case .sudoku, .futoshiki: Array(1...size)
        case .takuzu, .nonogram: [0, 1]
        }
    }
}
