import Foundation

/// A puzzle one player hands another: the recipe, not the board, so it stays small and nobody can
/// send a doctored grid. Both devices build the same puzzle from it.
public struct SharedPuzzle: Codable, Hashable, Sendable {
    public let kind: PuzzleKind
    public let difficulty: Difficulty
    public let seed: UInt64
    public let size: Int?
    public let version: Int

    /// Friend play sticks to the levels everyone can play for free, so it is never a way past
    /// Photons or a subscription.
    public static let levels: [Difficulty] = [.beginner, .easy, .medium]

    public init(kind: PuzzleKind, difficulty: Difficulty, seed: UInt64, size: Int? = nil,
                version: Int = PuzzleGenerator.currentVersion) {
        self.kind = kind
        self.difficulty = difficulty
        self.seed = seed
        self.size = size
        self.version = version
    }

    /// Nil for a puzzle above the free levels.
    public init?(sharing puzzle: Puzzle) {
        guard PuzzleKind.releasedKindsV1.contains(puzzle.kind), Self.levels.contains(puzzle.difficulty) else { return nil }
        self.init(kind: puzzle.kind, difficulty: puzzle.difficulty, seed: puzzle.seed,
                  size: PuzzleGenerator.supportedSizes(puzzle.kind).contains(puzzle.size) ? puzzle.size : nil)
    }

    public static func random(kind: PuzzleKind, difficulty: Difficulty) -> SharedPuzzle {
        SharedPuzzle(kind: kind, difficulty: difficulty, seed: UInt64.random(in: 1...UInt64.max))
    }

    /// Whether this app can build it. A newer app's recipe is refused, never guessed at.
    public var isPlayable: Bool {
        version == PuzzleGenerator.currentVersion && PuzzleKind.releasedKindsV1.contains(kind) && Self.levels.contains(difficulty)
            && (size.map { PuzzleGenerator.supportedSizes(kind).contains($0) } ?? true)
    }

    public func puzzle() -> Puzzle? {
        guard isPlayable else { return nil }
        return PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: seed, size: size, version: version)
    }
}
