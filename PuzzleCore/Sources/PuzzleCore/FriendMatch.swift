import Foundation

/// A turn-by-turn game between two players, carried in a Game Center turn or a Messages bubble.
/// Everything in it comes from another device, so it is checked before it is used.
public struct FriendMatch: Codable, Hashable, Sendable, Identifiable {
    public enum Mode: String, Codable, Sendable {
        /// Both solve the same puzzle; the faster time wins.
        case race
        /// One asks, the other sends a direction.
        case help
    }

    public struct Result: Codable, Hashable, Sendable {
        public let seconds: Int
        public let solved: Bool

        public init(seconds: Int, solved: Bool) {
            self.seconds = seconds
            self.solved = solved
        }
    }

    public enum Problem: Error, Equatable {
        case tooLarge, unreadable, wrongPuzzle, notAllowed
    }

    public static let formatVersion = 1
    /// Times from another device outside a week are refused.
    public static let seconds = 0...604_800
    /// Game Center and Messages both take far more; a real match is well under this.
    static let maxBytes = 4096

    public private(set) var version = FriendMatch.formatVersion
    public let id: UUID
    public let mode: Mode
    public let puzzle: SharedPuzzle
    /// The sender, as the carrying service names them.
    public let creator: String
    /// The other player, once they have answered (Messages doesn't name them up front).
    public private(set) var responder: String?
    public private(set) var creatorResult: Result?
    public private(set) var responderResult: Result?
    /// The asker's board, for `help`.
    public private(set) var board: [Int?]?
    public private(set) var hint: FriendHint?

    public static func race(_ puzzle: SharedPuzzle, from creator: String, result: Result? = nil) -> FriendMatch {
        FriendMatch(id: UUID(), mode: .race, puzzle: puzzle, creator: creator, creatorResult: result)
    }

    public static func help(_ puzzle: SharedPuzzle, from creator: String, board: [Int?]) -> FriendMatch {
        FriendMatch(id: UUID(), mode: .help, puzzle: puzzle, creator: creator, board: board)
    }

    public var isFinished: Bool {
        switch mode {
        // A sender who only passed the puzzle on has no time of their own.
        case .race: responderResult != nil
        case .help: hint != nil
        }
    }

    public func result(of player: String) -> Result? { player == creator ? creatorResult : responderResult }

    /// Who won a finished race; nil while it is open or for a tie.
    public var winner: String? {
        guard mode == .race, let a = creatorResult, let b = responderResult, let responder else { return nil }
        if a.solved != b.solved { return a.solved ? creator : responder }
        if !a.solved || a.seconds == b.seconds { return nil }
        return a.seconds < b.seconds ? creator : responder
    }

    /// Records a race time. A player's first result stands.
    public mutating func record(_ result: Result, by player: String) throws {
        guard mode == .race, Self.seconds.contains(result.seconds) else { throw Problem.notAllowed }
        if player == creator {
            guard creatorResult == nil else { throw Problem.notAllowed }
            creatorResult = result
        } else {
            guard responderResult == nil, responder == nil || responder == player else { throw Problem.notAllowed }
            responder = player
            responderResult = result
        }
    }

    public mutating func answer(_ hint: FriendHint, by player: String) throws {
        guard mode == .help, self.hint == nil, player != creator,
              let puzzle = puzzle.puzzle(), hint.isValid(for: puzzle) else { throw Problem.notAllowed }
        responder = player
        self.hint = hint
    }

    public func encoded() throws -> Data {
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maxBytes else { throw Problem.tooLarge }
        return data
    }

    public static func decode(_ data: Data) throws -> FriendMatch {
        guard data.count <= maxBytes else { throw Problem.tooLarge }
        guard let match = try? JSONDecoder().decode(FriendMatch.self, from: data),
              match.version == formatVersion else { throw Problem.unreadable }
        guard match.puzzle.isPlayable, let puzzle = match.puzzle.puzzle(),
              match.board.map({ $0.count == puzzle.cellCount }) ?? (match.mode == .race),
              match.hint.map({ $0.isValid(for: puzzle) }) ?? true,
              [match.creatorResult, match.responderResult].allSatisfy({ $0.map { seconds.contains($0.seconds) } ?? true }),
              // A move puzzle's position can't be carried by its board alone.
              match.mode == .race || !puzzle.kind.isMoveBased else { throw Problem.wrongPuzzle }
        return match
    }

    /// For a Messages bubble, which carries a web address.
    public func urlValue() throws -> String {
        try encoded().base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decode(urlValue: String) throws -> FriendMatch {
        guard urlValue.utf8.count <= maxBytes * 2 else { throw Problem.tooLarge }
        var base64 = urlValue.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64) else { throw Problem.unreadable }
        return try decode(data)
    }
}
