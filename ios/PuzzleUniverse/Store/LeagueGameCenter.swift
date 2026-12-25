import Foundation
import GameKit
import PuzzleCore

/// The league's friend boards: each league has a recurring weekly leaderboard of total seconds,
/// lowest first. The league itself still runs on the device against seeded rivals. Game Center's
/// weeks reset at one moment worldwide while league weeks follow the player's own midnight, so a
/// score near the boundary can land a week off.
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
    static func submit(weekSeconds: Double, league: League) {
        guard isEnabled, GKLocalPlayer.local.isAuthenticated, weekSeconds.isFinite, weekSeconds > 0 else { return }
        GKLeaderboard.submitScore(Int(weekSeconds.rounded()), context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [GameCenterCatalog.leagueLeaderboardID(league)]) { _ in }
    }
}
