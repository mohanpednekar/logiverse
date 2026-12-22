import Foundation
import GameKit
import PuzzleCore

/// Mirrors earned achievements to Game Center.
///
/// Off until the achievements exist in App Store Connect, so nothing here asks the player to
/// sign in. To turn it on: create one Game Center achievement per `Achievements.all` entry with
/// the id from `Achievement.gameCenterID` (title and description from the same entry, 100%
/// when earned, none hidden), add the Game Center capability, then set `isEnabled`. Earlier
/// achievements are sent again by `reportAll` after sign-in, so nobody loses one.
enum AchievementGameCenter {
    static let isEnabled = false

    @MainActor
    static func report(_ ids: [AchievementID]) {
        guard isEnabled, !ids.isEmpty, GKLocalPlayer.local.isAuthenticated else { return }
        let achievements = ids.map { id -> GKAchievement in
            let achievement = GKAchievement(identifier: Achievements.info(id).gameCenterID)
            achievement.percentComplete = 100
            achievement.showsCompletionBanner = false // The game shows its own.
            return achievement
        }
        GKAchievement.report(achievements) { _ in }
    }

    /// Sends everything earned so far, for a player who signs in after earning some.
    @MainActor
    static func reportAll(_ progress: AchievementProgress) {
        report(AchievementID.allCases.filter(progress.isEarned))
    }
}
