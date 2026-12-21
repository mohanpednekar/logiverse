import Foundation

/// The kinds of puzzle the universe contains. Raw values are stable identifiers
/// shared with the Android port and persisted in save data; never rename them.
public enum PuzzleKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case sudoku
    case futoshiki
    case takuzu
    case nonogram
    case latinSquare
    case magicSquare
    case maze

    public var id: String { rawValue }

    /// The name shown to players in the current device region.
    public var displayName: String { displayName(regionCode: PuzzleKind.currentRegionCode) }

    /// The name shown to players in a region (ISO 3166 code such as "JP").
    /// In Japan, 数独/SUDOKU is Nikoli's registered trademark, so Sudoku goes by
    /// its generic name, Number Place, there. See docs/puzzle-clearance.md.
    public func displayName(regionCode: String?) -> String {
        switch self {
        case .sudoku: regionCode?.uppercased() == "JP" ? "Number Place" : "Sudoku"
        case .futoshiki: "Futoshiki"
        case .takuzu: "Binary Puzzle"
        case .nonogram: "Nonogram"
        case .latinSquare: "Latin Square"
        case .magicSquare: "Magic Square"
        case .maze: "Maze"
        }
    }

    /// The device's region code, read from the locale identifier (for example
    /// "ja_JP" or "en_JP@calendar=japanese" gives "JP") so it works on every platform.
    public static var currentRegionCode: String? { regionCode(fromLocaleIdentifier: Locale.current.identifier) }

    static func regionCode(fromLocaleIdentifier identifier: String) -> String? {
        let base = identifier.split(separator: "@").first.map(String.init) ?? identifier
        let parts = base.split(whereSeparator: { $0 == "_" || $0 == "-" })
        guard let region = parts.dropFirst().last(where: { $0.count == 2 && $0.allSatisfy(\.isLetter) }) else { return nil }
        return region.uppercased()
    }

    public var tagline: String {
        switch self {
        case .sudoku: "Fill every row, column and box with 1–9."
        case .futoshiki: "A Latin square bound by greater-than signs."
        case .takuzu: "Balance suns and moons. No three in a row."
        case .nonogram: "Paint the hidden picture from the number clues."
        case .latinSquare: "Every number once in each row and column."
        case .magicSquare: "Every row, column and diagonal adds up the same."
        case .maze: "Find the one path from the entrance to the exit."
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
        case .latinSquare:
            [
                "Place a number from 1 to N in every cell (N is the grid size).",
                "Each row and column contains every number exactly once.",
            ]
        case .magicSquare:
            [
                "Place each number from 1 to N² exactly once (N is the grid size).",
                "Every row, every column and both long diagonals add up to the same total.",
                "That total is shown above the board: 15 for a 3×3 square, 34 for a 4×4 and 65 for a 5×5.",
                "Running totals beside each row, below each column and in the corner for the diagonals show how far each line has got.",
            ]
        case .maze:
            [
                "Draw the path from the entrance on the left edge to the exit on the right.",
                "Tap a cell to add it to your path or take it off, or drag to draw through several.",
                "The path can't pass through walls, and there is exactly one way through.",
            ]
        }
    }

    /// Kinds played by selecting a cell and entering a number from a pad.
    public var usesNumberPad: Bool {
        switch self {
        case .sudoku, .futoshiki, .latinSquare, .magicSquare: true
        case .takuzu, .nonogram, .maze: false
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
/// - sudoku / futoshiki / latinSquare: 1...size
/// - magicSquare: 1...size²
/// - takuzu: 0 (moon) or 1 (sun)
/// - nonogram: 0 (empty) or 1 (filled)
/// - maze: 1 (on the path) or 0; entries use nil for "not on the path"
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
    /// Per-cell board data for kinds that need more than clues. Maze: each cell's open sides
    /// (see `Maze`). Optional so saves from before it existed still load.
    public let layout: [Int]?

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
        columnClues: [[Int]] = [],
        layout: [Int]? = nil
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
        self.layout = layout
    }

    /// The values a player can enter into a cell.
    public var symbols: [Int] {
        switch kind {
        case .sudoku, .futoshiki, .latinSquare: Array(1...size)
        case .magicSquare: Array(1...(size * size))
        case .takuzu, .nonogram: [0, 1]
        case .maze: [1]
        }
    }

    /// Magic squares only: the total every row, column and long diagonal must reach.
    public var magicConstant: Int? {
        kind == .magicSquare ? MagicSquare.constant(size) : nil
    }
}
