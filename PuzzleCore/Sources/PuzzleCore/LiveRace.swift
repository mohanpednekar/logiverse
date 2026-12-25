import Foundation

/// A real-time race between two players over a Game Center match. Each side feeds in what it
/// receives and sends what comes back. The player with the lower id picks the puzzle's start, so
/// both count down from the same message.
public struct LiveRace: Sendable {
    public enum Message: Codable, Equatable, Sendable {
        case hello(version: Int)
        case start(SharedPuzzle)
        case progress(Double)
        case finished(seconds: Int)
        case forfeit
    }

    public enum Phase: Equatable, Sendable {
        case waiting, playing, over
    }

    public enum Outcome: Equatable, Sendable {
        case won, lost, tied
    }

    public static let version = 1

    public let me: String
    public let opponent: String
    public private(set) var phase = Phase.waiting
    public private(set) var puzzle: SharedPuzzle?
    public private(set) var opponentProgress = 0.0
    public private(set) var mySeconds: Int?
    public private(set) var theirSeconds: Int?
    /// Set when the other player's app speaks another version.
    public private(set) var isIncompatible = false
    /// Set when the race ended before it started: nobody wins that.
    public private(set) var isUnanswered = false
    private var forfeited: Bool?
    private let offer: SharedPuzzle

    /// `offer` is the puzzle this side would play; the host's is used.
    public init(me: String, opponent: String, offer: SharedPuzzle) {
        self.me = me
        self.opponent = opponent
        self.offer = offer
    }

    public var isHost: Bool { me < opponent }

    public var opening: [Message] { [.hello(version: Self.version)] }

    public mutating func receive(_ message: Message) -> [Message] {
        guard phase != .over else {
            // A finish that crossed with mine on the wire still counts.
            if case .finished(let seconds) = message, theirSeconds == nil, FriendMatch.seconds.contains(seconds) {
                theirSeconds = seconds
            }
            return []
        }
        switch message {
        case .hello(let version):
            guard version == Self.version else {
                isIncompatible = true
                phase = .over
                return []
            }
            // A repeated hello means my start never arrived: say it again.
            if isHost, phase == .playing, let puzzle { return [.start(puzzle)] }
            guard isHost, phase == .waiting else { return [] }
            puzzle = offer
            phase = .playing
            return [.start(offer)]
        case .start(let shared):
            guard !isHost, phase == .waiting, shared.isPlayable else { return [] }
            puzzle = shared
            phase = .playing
        case .progress(let value):
            if value.isFinite { opponentProgress = min(1, max(0, value)) }
        case .finished(let seconds):
            guard phase == .playing, theirSeconds == nil, FriendMatch.seconds.contains(seconds) else { return [] }
            theirSeconds = seconds
            opponentProgress = 1
            if mySeconds != nil { phase = .over }
        case .forfeit:
            disconnected()
        }
        return []
    }

    public mutating func finish(seconds: Int) -> [Message] {
        guard phase == .playing, mySeconds == nil else { return [] }
        let time = min(max(0, seconds), FriendMatch.seconds.upperBound)
        mySeconds = time
        if theirSeconds != nil { phase = .over }
        return [.finished(seconds: time)]
    }

    public mutating func forfeit() -> [Message] {
        guard phase != .over else { return [] }
        forfeited = true
        phase = .over
        return [.forfeit]
    }

    /// The other player dropped out. Once they have posted a time, it stays the time to beat.
    public mutating func disconnected() {
        guard phase != .over else { return }
        if phase == .waiting {
            isUnanswered = true
            phase = .over
            return
        }
        guard theirSeconds == nil else { return }
        forfeited = false
        phase = .over
    }

    /// Nil until the race is decided: both have finished, or one has left.
    public var outcome: Outcome? {
        if let forfeited { return forfeited ? .lost : .won }
        switch (mySeconds, theirSeconds) {
        case (let a?, let b?): return a == b ? .tied : (a < b ? .won : .lost)
        default: return nil
        }
    }
}
