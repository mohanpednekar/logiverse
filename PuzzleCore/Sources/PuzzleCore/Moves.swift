import Foundation

/// A move in a puzzle played by moving pieces rather than filling cells: a peg jumping from
/// one hole to another, or the seeds of one pit being sown (`from == to`, the pit's cell).
public struct PuzzleMove: Codable, Hashable, Sendable {
    public let from: Int
    public let to: Int

    public init(from: Int, to: Int) {
        self.from = from
        self.to = to
    }
}

/// Rules shared by the move-based kinds (peg solitaire, the sowing games, the Tower of Hanoi
/// and water jugs).
public enum MoveRules {
    /// The board after `move`, or nil if the move isn't allowed in this position.
    public static func result(of move: PuzzleMove, in p: Puzzle, entries: [Int?]) -> [Int?]? {
        switch p.kind {
        case .pegSolitaire: PegSolitaire.result(of: move, in: p, entries: entries)
        case .sowing: Sowing.result(of: move, in: p, entries: entries)
        case .storehouseSowing: StorehouseSowing.result(of: move, in: p, entries: entries)
        case .towerOfHanoi: TowerOfHanoi.result(of: move, in: p, entries: entries)
        case .waterJugs: WaterJugs.result(of: move, in: p, entries: entries)
        case .slidingTiles: SlidingTiles.result(of: move, in: p, entries: entries)
        default: nil
        }
    }

    /// Every move allowed in this position (empty once the puzzle is stuck or finished).
    public static func legalMoves(in p: Puzzle, entries: [Int?]) -> [PuzzleMove] {
        switch p.kind {
        case .pegSolitaire: PegSolitaire.legalMoves(in: p, entries: entries)
        case .sowing: Sowing.legalMoves(in: p, entries: entries)
        case .storehouseSowing: StorehouseSowing.legalMoves(in: p, entries: entries)
        case .towerOfHanoi: TowerOfHanoi.legalMoves(in: p, entries: entries)
        case .waterJugs: WaterJugs.legalMoves(in: p, entries: entries)
        case .slidingTiles: SlidingTiles.legalMoves(in: p, entries: entries)
        default: []
        }
    }

    /// The move limit, for kinds that have one (all but peg solitaire).
    public static func moveLimit(of p: Puzzle) -> Int? {
        switch p.kind {
        case .sowing: Sowing.limit(p)
        case .storehouseSowing: StorehouseSowing.limit(p)
        case .towerOfHanoi: TowerOfHanoi.limit(p)
        case .waterJugs: WaterJugs.limit(p)
        case .slidingTiles: SlidingTiles.limit(p)
        default: nil
        }
    }

    /// The first move of a way to finish from here within the moves left, or nil if there is
    /// none (or the puzzle is already finished).
    public static func nextMove(in p: Puzzle, entries: [Int?], movesMade: Int) -> PuzzleMove? {
        switch p.kind {
        case .pegSolitaire:
            return PegSolitaire.solve(p, entries: entries)?.first
        case .sowing:
            let budget = (moveLimit(of: p) ?? 0) - movesMade
            guard budget > 0 else { return nil }
            return Sowing.solve(p, entries: entries, budget: budget)?.first
        case .storehouseSowing:
            let budget = (moveLimit(of: p) ?? 0) - movesMade
            guard budget > 0 else { return nil }
            return StorehouseSowing.solve(p, entries: entries, budget: budget)?.first
        case .towerOfHanoi:
            let budget = (moveLimit(of: p) ?? 0) - movesMade
            guard budget > 0 else { return nil }
            return TowerOfHanoi.solve(p, entries: entries, budget: budget)?.first
        case .slidingTiles:
            return SlidingTiles.next(in: p, entries: entries, budget: (moveLimit(of: p) ?? 0) - movesMade)
        case .waterJugs:
            let budget = (moveLimit(of: p) ?? 0) - movesMade
            guard budget > 0 else { return nil }
            return WaterJugs.solve(p, entries: entries, budget: budget)?.first
        default:
            return nil
        }
    }
}
