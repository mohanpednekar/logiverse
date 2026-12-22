import Foundation
import GameKit

/// The league's Game Center board: a recurring weekly leaderboard of total seconds, lowest first.
///
/// Off until the leaderboard exists in App Store Connect. Until then the league runs entirely on
/// the device against seeded rivals, and nothing here asks the player to sign in. To turn it on:
/// create the leaderboard below (recurring, weekly, starting on a Monday; score format "Elapsed
/// time", sort "Low to high"), add the Game Center capability, then set `isEnabled`. The League
/// tab signs in when it opens. Game Center's weeks reset at one moment worldwide while league
/// weeks follow the player's own midnight, so a score near the boundary can land a week off.
enum LeagueGameCenter {
    static let isEnabled = false
    static let weeklyLeaderboardID = "logiverse.league.weekly"

    /// Signs in to Game Center, quietly if the player already is.
    @MainActor
    static func authenticate() {
        guard isEnabled else { return }
        GKLocalPlayer.local.authenticateHandler = { _, _ in }
    }

    /// Submits the week's total so far (unplayed days count the cap, so it only falls as the week
    /// goes on, and Game Center keeps the lowest). It's always the whole Monday-to-Sunday week,
    /// even in the week a player joined, so every score on the shared board covers the same days.
    @MainActor
    static func submit(weekSeconds: Double) {
        guard isEnabled, GKLocalPlayer.local.isAuthenticated, weekSeconds.isFinite, weekSeconds > 0 else { return }
        GKLeaderboard.submitScore(Int(weekSeconds.rounded()), context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [weeklyLeaderboardID]) { _ in }
    }
}
