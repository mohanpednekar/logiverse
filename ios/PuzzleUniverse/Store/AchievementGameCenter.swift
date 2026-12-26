import Foundation
import GameKit
import PuzzleCore

/// Mirrors earned achievements to Game Center.
///
/// The items come from `gamecenter.json`, set up in App Store Connect by
/// `tools/game-center-setup.mjs`. Until they exist there, reports are simply ignored by Game
/// Center, and `reportAll` sends everything again after each sign-in, so nobody loses one.
enum AchievementGameCenter {
    static let isEnabled = true

    @MainActor
    static func report(_ ids: [AchievementID]) {
        // Historical local League simulations did not have actual ranked proof.
        let eligible = ids.filter { Achievements.info($0).category != .leagues }
        guard isEnabled, !eligible.isEmpty, GKLocalPlayer.local.isAuthenticated else { return }
        let achievements = eligible.map { id -> GKAchievement in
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
