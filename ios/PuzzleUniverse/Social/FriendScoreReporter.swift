import Foundation
import GameKit
import PuzzleCore

/// Sends what friends compare to Game Center: daily level times and the streak. Only the
/// player's own save reports, never dev mode's.
@MainActor
enum FriendScoreReporter {
    /// Called for each counted daily solve.
    static func dailySolved(_ session: GameSession, day: DayKey, set: [PuzzleKind], streak: Int,
                            defaults: UserDefaults, saveKey: String) {
        sendStreak(streak)
        let tier = session.puzzle.difficulty
        guard let board = GameCenterCatalog.dailyLeaderboardID(tier) else { return }
        let key = saveKey + ".friend-times"
        var log = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(DailyTimeLog.self, from: $0) }
            ?? DailyTimeLog()
        let score = log.record(day: day, tier: tier, kind: session.puzzle.kind, seconds: session.effectiveElapsed,
                               typical: Achievements.typicalSeconds(for: session.puzzle),
                               aided: session.hintsUsed > 0 || session.checksUsed > 0, set: set)
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: key) }
        if let score { submit(score, context: FriendScores.context(for: day), board: board) }
    }

    static func sendStreak(_ days: Int) {
        guard days > 0 else { return }
        submit(days, context: 0, board: GameCenterCatalog.bestStreakLeaderboardID)
    }

    private static func submit(_ score: Int, context: Int, board: String) {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        GKLeaderboard.submitScore(score, context: context, player: GKLocalPlayer.local,
                                  leaderboardIDs: [board]) { _ in }
    }
}
