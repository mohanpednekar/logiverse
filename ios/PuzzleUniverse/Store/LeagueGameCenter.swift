import Foundation
import GameKit
import PuzzleCore

/// The league's boards: each league has a recurring weekly leaderboard of total seconds, lowest
/// first. Its entries are the real players in the league table; seeded rivals only fill the
/// places still empty. Game Center's weeks reset at one moment worldwide while league weeks
/// follow the player's own midnight, so a score near the boundary can land a week off. Every
/// player of a league shares one group of the board's top 99, which needs real cohorts once a
/// league has more players than that.
enum LeagueGameCenter {
    static let isEnabled = true
    /// The single board earlier builds reserved; the canonical map still keeps clear of it.
    static let weeklyLeaderboardID = "logiverse.league.weekly"

    @MainActor
    static func authenticate() {
        guard isEnabled else { return }
        GameCenter.shared.authenticate()
    }

    /// Submits the week's total so far (unplayed days count the cap, so it only falls as the week
    /// goes on, and Game Center keeps the lowest). It's always the whole Monday-to-Sunday week,
    /// even in the week a player joined, so every score on a board covers the same days.
    @MainActor
    static func submit(weekSeconds: Double, playedThrough: Int, league: League) {
        guard isEnabled, GKLocalPlayer.local.isAuthenticated, weekSeconds.isFinite, weekSeconds > 0 else { return }
        GKLeaderboard.submitScore(Int(weekSeconds.rounded()), context: playedThrough, player: GKLocalPlayer.local,
                                  leaderboardIDs: [GameCenterCatalog.leagueLeaderboardID(league)]) { _ in }
    }

    /// Loads the other players on the week's board and remembers them for offline and for
    /// settling the week. Nil when Game Center can't say.
    @MainActor
    static func players(week: LeagueWeek, league: League) async -> [LeagueRival]? {
        guard isEnabled, GKLocalPlayer.local.isAuthenticated,
              var board = try? await GKLeaderboard.loadLeaderboards(
                IDs: [GameCenterCatalog.leagueLeaderboardID(league)]).first else { return nil }
        if !covers(board, week) {
            let previous: GKLeaderboard? = try? await board.loadPreviousOccurrence()
            guard let previous, covers(previous, week) else { return nil }
            board = previous
        }
        guard let loaded = try? await board.loadEntries(for: .global, timeScope: .allTime,
                                                        range: NSRange(location: 1, length: 100)) else { return nil }
        let me = GKLocalPlayer.local.gamePlayerID
        let players = loaded.1.filter { $0.player.gamePlayerID != me }.compactMap {
            LeagueRival(player: $0.player.displayName, weekSeconds: Double($0.score), playedThrough: Int($0.context))
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(players), forKey: cacheKey(week, league))
        return players
    }

    /// The players last seen on that week's board.
    static func cachedPlayers(week: LeagueWeek, league: League) -> [LeagueRival] {
        UserDefaults.standard.data(forKey: cacheKey(week, league))
            .flatMap { try? JSONDecoder().decode([LeagueRival].self, from: $0) } ?? []
    }

    private static func cacheKey(_ week: LeagueWeek, _ league: League) -> String {
        "logiverse.league-players.\(week).\(league.rawValue)"
    }

    /// Whether this occurrence of the board is the league's week.
    private static func covers(_ board: GKLeaderboard, _ week: LeagueWeek) -> Bool {
        guard let start = board.startDate else { return false }
        return abs(start.timeIntervalSince(week.monday.date())) < 2 * 86400
    }
}
