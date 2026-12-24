import Foundation

/// Every Game Center item the app uses, from `gamecenter.json`. The same file drives the App
/// Store Connect setup script (`tools/game-center-setup.mjs`), so the ids can't drift apart.
public struct GameCenterCatalog: Codable, Hashable, Sendable {
    public struct Leaderboard: Codable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let description: String
        /// An App Store Connect score format, such as `ELAPSED_TIME_SECOND`.
        public let format: String
        /// `ASC` (lowest wins) or `DESC`.
        public let sort: String
        /// `daily`, `weekly` or nil for a classic board.
        public let recurrence: String?
    }

    public struct AchievementItem: Codable, Hashable, Sendable {
        public let id: String
        public let title: String
        public let description: String
        public let points: Int
    }

    public struct Activity: Codable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let description: String
        public let playStyle: String
        public let minPlayers: Int?
        public let maxPlayers: Int?
    }

    public struct Challenge: Codable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let description: String
        public let leaderboard: String
    }

    public let leaderboards: [Leaderboard]
    public let achievements: [AchievementItem]
    public let activities: [Activity]
    public let challenges: [Challenge]

    public static let bundled: GameCenterCatalog = bundledPuzzleResource("gamecenter")
        .flatMap { try? JSONDecoder().decode(GameCenterCatalog.self, from: $0) }
        ?? GameCenterCatalog(leaderboards: [], achievements: [], activities: [], challenges: [])

    // MARK: Ids

    public static let bestStreakLeaderboardID = "logiverse.streak.best"
    public static let todayActivityID = "logiverse.activity.today"
    public static let leagueActivityID = "logiverse.activity.league"
    public static let raceActivityID = "logiverse.activity.race"

    /// The daily board of a ladder level, for the levels that are free to everyone.
    public static func dailyLeaderboardID(_ tier: Difficulty) -> String? {
        switch tier {
        case .beginner: "logiverse.daily.lunar"
        case .easy: "logiverse.daily.solar"
        case .medium: "logiverse.daily.stellar"
        case .hard, .expert: nil
        }
    }

    /// Each league has its own weekly board, since leagues play different difficulties.
    public static func leagueLeaderboardID(_ league: League) -> String {
        "logiverse.league.weekly.\(String(describing: league))"
    }
}
