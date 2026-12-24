import Foundation
import GameKit
import PuzzleCore

/// Sends what friends compare to Game Center: daily level times and the best streak. Only the
/// player's own save reports, never dev mode's.
///
/// The streak board also drives a challenge, where every submission uses up an attempt, so a
/// value is only sent when it beats the last one sent for this player.
@MainActor
enum FriendScoreReporter {
    /// A daily level score earned while signed out, kept for the rest of its day.
    private struct Pending: Codable {
        var score: Int
        var context: Int
        var board: String
    }

    /// Called for each counted daily solve.
    static func dailySolved(_ session: GameSession, day: DayKey, set: [PuzzleKind], bestStreak: Int,
                            defaults: UserDefaults, saveKey: String) {
        sendStreak(bestStreak, defaults: defaults, saveKey: saveKey)
        let tier = session.puzzle.difficulty
        guard let board = GameCenterCatalog.dailyLeaderboardID(tier) else { return }
        var log = load(defaults, saveKey)
        let score = log.record(day: day, tier: tier, kind: session.puzzle.kind, seconds: session.effectiveElapsed,
                               typical: Achievements.typicalSeconds(for: session.puzzle),
                               aided: session.hintsUsed > 0 || session.checksUsed > 0, set: set)
        store(log, defaults, saveKey)
        guard let score else { return }
        let result = Pending(score: score, context: FriendScores.context(for: day), board: board)
        if !submit(result.score, context: result.context, board: result.board) {
            setPending(pending(defaults, saveKey) + [result], defaults, saveKey)
        }
    }

    /// A restarted daily can no longer score.
    static func restarted(_ puzzle: Puzzle, day: DayKey, defaults: UserDefaults, saveKey: String) {
        var log = load(defaults, saveKey)
        log.disqualify(day: day, tier: puzzle.difficulty, kind: puzzle.kind)
        store(log, defaults, saveKey)
    }

    /// After signing in: today's waiting scores, and the streak if it has not been sent.
    static func sendMissed(today: DayKey, bestStreak: Int, defaults: UserDefaults, saveKey: String) {
        sendStreak(bestStreak, defaults: defaults, saveKey: saveKey)
        let context = FriendScores.context(for: today)
        let waiting = pending(defaults, saveKey).filter { $0.context == context }
        setPending(waiting.filter { !submit($0.score, context: $0.context, board: $0.board) }, defaults, saveKey)
    }

    private static func sendStreak(_ days: Int, defaults: UserDefaults, saveKey: String) {
        guard days > 0, GKLocalPlayer.local.isAuthenticated else { return }
        let key = saveKey + ".sent-streak." + GKLocalPlayer.local.gamePlayerID
        guard days > defaults.integer(forKey: key) else { return }
        if submit(days, context: 0, board: GameCenterCatalog.bestStreakLeaderboardID) {
            defaults.set(days, forKey: key)
        }
    }

    private static func load(_ defaults: UserDefaults, _ saveKey: String) -> DailyTimeLog {
        defaults.data(forKey: saveKey + ".friend-times")
            .flatMap { try? JSONDecoder().decode(DailyTimeLog.self, from: $0) } ?? DailyTimeLog()
    }

    private static func store(_ log: DailyTimeLog, _ defaults: UserDefaults, _ saveKey: String) {
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: saveKey + ".friend-times") }
    }

    private static func pending(_ defaults: UserDefaults, _ saveKey: String) -> [Pending] {
        defaults.data(forKey: saveKey + ".friend-pending")
            .flatMap { try? JSONDecoder().decode([Pending].self, from: $0) } ?? []
    }

    private static func setPending(_ list: [Pending], _ defaults: UserDefaults, _ saveKey: String) {
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: saveKey + ".friend-pending") }
    }

    /// False when signed out, so the caller can keep the score.
    private static func submit(_ score: Int, context: Int, board: String) -> Bool {
        guard GKLocalPlayer.local.isAuthenticated else { return false }
        GKLeaderboard.submitScore(score, context: context, player: GKLocalPlayer.local,
                                  leaderboardIDs: [board]) { _ in }
        return true
    }
}
