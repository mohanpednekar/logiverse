import Foundation

/// Tiny practice is account-scoped but separate from the ordinary puzzle, reward and
/// competitive ledgers. No phone/Watch-local legacy record is imported here.
public struct CanonicalTinyPractice: Codable, Equatable, Sendable {
    public struct Board: Codable, Equatable, Sendable {
        public let attempt: UUID
        public let type: TinyPuzzle
        public var session: GameSession
    }
    public private(set) var revision: UInt64 = 0
    public private(set) var board: Board?
    public private(set) var solved: [TinyPuzzle: Int] = [:]
    public init() {}

    public func validate() throws {
        guard solved.values.allSatisfy({ $0 >= 0 }) else { throw CanonicalSyncError.malformedState }
        guard let board else { return }
        let session = board.session
        let count = board.type.size * board.type.size
        guard session.puzzle.kind == board.type.kind, session.puzzle.size == board.type.size,
              session.puzzle.givens.count == count, session.puzzle.solution.count == count,
              session.entries.count == count, session.notes.count == count,
              session.entries.allSatisfy({ board.type.symbols.contains($0) }),
              session.history.allSatisfy({ session.entries.indices.contains($0.cell) }),
              session.elapsed.isFinite, session.elapsed >= 0,
              session.dailyDay == nil, session.packLevel == nil, session.leagueAttempt == nil else {
            throw CanonicalSyncError.malformedState
        }
    }

    public mutating func apply(_ operation: CanonicalWatchOperation, seed: UInt64, elapsed: TimeInterval) throws -> Set<String> {
        try validate()
        guard operation.expectedRevision == revision, operation.expectedAttempt == board?.attempt,
              revision < UInt64.max, elapsed.isFinite, (0.0...15.0).contains(elapsed) else {
            throw CanonicalSyncError.staleRevision
        }
        var events = Set<String>()
        switch operation.action {
        case let .begin(type, replace):
            if let board, !board.session.completed, !replace { throw CanonicalSyncError.invalidIntent }
            board = Board(attempt: operation.id, type: type, session: GameSession(puzzle: type.generate(seed: seed)))
        default:
            guard var current = board, !current.session.completed,
                  current.session.puzzle.kind == current.type.kind, current.session.puzzle.size == current.type.size,
                  current.session.entries.count == current.session.puzzle.cellCount,
                  current.session.leagueAttempt == nil, current.session.dailyDay == nil, current.session.packLevel == nil else {
                throw CanonicalSyncError.invalidIntent
            }
            if ClockStart.isRunning(current.session) { current.session.elapsed += elapsed }
            guard current.session.elapsed.isFinite else { throw CanonicalSyncError.invalidIntent }
            switch operation.action {
            case .begin: throw CanonicalSyncError.invalidIntent
            case .tap(let cell):
                guard current.session.entries.indices.contains(cell),
                      current.type.tap(cell, session: &current.session) else { throw CanonicalSyncError.invalidIntent }
            case let .set(cell, value):
                guard current.session.entries.indices.contains(cell), current.type.symbols.contains(value),
                      current.session.set(cell, to: value) else { throw CanonicalSyncError.invalidIntent }
            case .undo:
                guard current.session.undo() != nil else { throw CanonicalSyncError.invalidIntent }
            case .resume, .pause: break
            case .checkpoint:
                guard ClockStart.isRunning(current.session), elapsed > 0 else { throw CanonicalSyncError.invalidIntent }
            }
            if current.session.completed {
                let count = solved[current.type, default: 0]
                guard count >= 0, count < Int.max else { throw CanonicalSyncError.invalidIntent }
                solved[current.type] = count + 1
                events.insert("watch-tiny-solve:\(current.attempt.uuidString)")
            }
            board = current
        }
        revision += 1
        return events
    }
}

/// One user action, not a candidate board, time, seed, currency, or score. The
/// phone supplies the seed and measured bounded active interval.
public struct CanonicalWatchOperation: Codable, Equatable, Sendable {
    public enum Action: Codable, Equatable, Sendable {
        case begin(TinyPuzzle, replace: Bool)
        case tap(Int)
        case set(Int, Int?)
        case undo, resume, pause, checkpoint
    }
    public let id: UUID
    public let expectedRevision: UInt64
    public let expectedAttempt: UUID?
    public let action: Action

    public init(id: UUID, expectedRevision: UInt64, expectedAttempt: UUID?, action: Action) {
        self.id = id
        self.expectedRevision = expectedRevision
        self.expectedAttempt = expectedAttempt
        self.action = action
    }
}

public enum CanonicalWatchRequest: Codable, Equatable, Sendable {
    case hello(client: UUID)
    case operation(client: UUID, token: UUID, command: CanonicalWatchOperation)
}

/// Compact acknowledged presentation only. No solutions, arbitrary notes,
/// undo history, account ID, or restorable canonical payload leaves the phone.
public struct CanonicalTinyPresentation: Codable, Equatable, Sendable {
    public struct Board: Codable, Equatable, Sendable {
        public let attempt: UUID
        public let type: TinyPuzzle
        public let entries: [Int?]
        public let given: Set<Int>
        public let conflicts: Set<Int>
        public let completed: Bool
        public let elapsed: TimeInterval
        public let clockStarted: Bool
        public let canUndo: Bool
        public let nextUndoPenalty: Int
    }
    public let revision: UInt64
    public let board: Board?
    public let solved: [TinyPuzzle: Int]
    public var isValid: Bool {
        guard solved.values.allSatisfy({ $0 >= 0 }) else { return false }
        guard let board else { return true }
        return board.entries.count == board.type.size * board.type.size &&
            board.entries.allSatisfy({ board.type.symbols.contains($0) }) &&
            board.given.allSatisfy({ board.entries.indices.contains($0) }) &&
            board.conflicts.allSatisfy({ board.entries.indices.contains($0) }) &&
            board.elapsed.isFinite && board.elapsed >= 0 && board.nextUndoPenalty >= 0
    }
    public init(_ practice: CanonicalTinyPractice) {
        revision = practice.revision
        solved = practice.solved
        board = practice.board.map { value in
            Board(attempt: value.attempt, type: value.type, entries: value.session.entries,
                given: Set(value.session.puzzle.givens.indices.filter { value.session.puzzle.givens[$0] != nil }),
                conflicts: value.session.conflicts, completed: value.session.completed, elapsed: value.session.effectiveElapsed,
                clockStarted: ClockStart.isRunning(value.session), canUndo: value.session.canUndo,
                nextUndoPenalty: value.session.nextUndoPenaltySeconds)
        }
    }
}

public enum CanonicalWatchReply: Codable, Equatable, Sendable {
    case confirmed(client: UUID, token: UUID, operation: UUID?, practice: CanonicalTinyPresentation)
    case unavailable
}

/// Ephemeral connection capability, minted by the authenticated phone only.
public struct CanonicalWatchLease: Equatable, Sendable {
    public let client: UUID
    public let token: UUID
    public let scope: CanonicalScope
    public let writer: CanonicalWriter
    public init(client: UUID, token: UUID, scope: CanonicalScope, writer: CanonicalWriter) {
        self.client = client
        self.token = token
        self.scope = scope
        self.writer = writer
    }
    public func authorizes(client: UUID, token: UUID, scope: CanonicalScope, writer: CanonicalWriter?) -> Bool {
        self.client == client && self.token == token && self.scope == scope && self.writer == writer &&
            scope.environment == .internalTest
    }
}
