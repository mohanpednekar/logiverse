import Foundation

/// When a game's clock starts. Solo players start it themselves with their first move, so
/// reading the board before touching it is free. Multiplayer rounds start everyone at once
/// after a shared countdown, so nobody waits on anyone else's first move.
public enum ClockStart: Hashable, Sendable {
    /// The clock waits for the player's first move (an entry, a note, a jump, a hint).
    case firstMove
    /// A countdown of this many seconds, with a tick each second, then the clock runs.
    /// The board can't be played until it finishes.
    case countdown(seconds: Int)

    /// Every solo mode: daily, quick play and pack levels.
    public static let solo = ClockStart.firstMove
    /// Every multiplayer mode: ten seconds to get ready, then go.
    public static let multiplayer = ClockStart.countdown(seconds: 10)

    /// Seconds to count down before the clock runs (0 for `firstMove`).
    public var countdownSeconds: Int {
        if case .countdown(let seconds) = self { return max(0, seconds) }
        return 0
    }

    /// Whether the running clock ticks (a faint haptic each second). Multiplayer only: solo
    /// play stays quiet.
    public var ticksDuringPlay: Bool { countdownSeconds > 0 }

    /// Competitive rounds: everyone races the same board at once.
    public var isCompetitive: Bool { countdownSeconds > 0 }

    /// Whether the Hint button is offered. Competitive rounds have no hints, so nobody gets help
    /// the others don't.
    public var allowsHints: Bool { !isCompetitive }

    /// Whether a game in this state has been played (time on the clock, any move made, or a hint
    /// opened). Its clock has started, so a reopened one opens paused and carries on with Resume.
    public static func isRunning(_ session: GameSession) -> Bool {
        session.elapsed > 0 || !session.history.isEmpty || session.hintsUsed > 0 || session.undoCount > 0
    }
}
