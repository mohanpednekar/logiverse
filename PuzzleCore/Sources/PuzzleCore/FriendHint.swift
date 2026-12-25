import Foundation

/// A friend's hint: where to look, never what to put there. It is picked from a list, so there is
/// no free text to moderate and no way to type the answer.
public struct FriendHint: Codable, Hashable, Sendable {
    public enum Area: String, Codable, Sendable {
        case row, column, box
        /// Pegs, pits or jugs in the move puzzles.
        case spot
    }

    public let area: Area
    /// Counted from 0.
    public let index: Int

    public init(area: Area, index: Int) {
        self.area = area
        self.index = index
    }

    /// The pegs, pits or jugs of a move puzzle, as board cells in the order they are counted.
    private static func spots(_ puzzle: Puzzle) -> [Int]? {
        switch puzzle.kind {
        case .towerOfHanoi: Array(0..<TowerOfHanoi.pegs)
        case .waterJugs: [0, 1, 2]
        case .sowing: Array(Sowing.ring(puzzle.size).dropFirst())
        case .storehouseSowing: Array(StorehouseSowing.path(puzzle.size).dropFirst())
        default: nil
        }
    }

    /// Every hint that makes sense for a puzzle.
    public static func choices(for puzzle: Puzzle) -> [FriendHint] {
        if let spots = spots(puzzle) { return spots.indices.map { FriendHint(area: .spot, index: $0) } }
        let lines = (0..<puzzle.size).map { FriendHint(area: .row, index: $0) }
            + (0..<puzzle.size).map { FriendHint(area: .column, index: $0) }
        guard puzzle.kind == .sudoku else { return lines }
        return lines + (0..<9).map { FriendHint(area: .box, index: $0) }
    }

    public func isValid(for puzzle: Puzzle) -> Bool { Self.choices(for: puzzle).contains(self) }

    public func text(for puzzle: Puzzle) -> String {
        switch area {
        case .row: return "Look at row \(index + 1)."
        case .column: return "Look at column \(index + 1)."
        case .box: return "Look at \(Hints.boxName(index))."
        case .spot:
            let thing = switch puzzle.kind {
            case .towerOfHanoi: "peg"
            case .waterJugs: "jug"
            default: "pit"
            }
            return "Look at \(thing) \(index + 1)."
        }
    }

    /// The board cells to light up.
    public func cells(for puzzle: Puzzle) -> [Int] {
        guard isValid(for: puzzle) else { return [] }
        let n = puzzle.size
        switch area {
        case .row: return Hints.rowCells(index, n)
        case .column: return Hints.columnCells(index, n)
        case .box:
            let r0 = (index / 3) * 3, c0 = (index % 3) * 3
            return (0..<9).map { (r0 + $0 / 3) * 9 + c0 + $0 % 3 }
        case .spot: return Self.spots(puzzle).map { [$0[index]] } ?? []
        }
    }
}
