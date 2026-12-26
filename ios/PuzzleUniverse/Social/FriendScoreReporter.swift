import Foundation

/// Solo daily and streak progress is not entitlement-neutral ranked evidence. Do not
/// publish or replay legacy scores until a separate fair admission exists.
@MainActor
enum FriendScoreReporter {
    static func discardUnverifiedScores(defaults: UserDefaults, saveKey: String) {
        defaults.removeObject(forKey: saveKey + ".friend-times")
        defaults.removeObject(forKey: saveKey + ".friend-pending")
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(saveKey + ".sent-streak.") {
            defaults.removeObject(forKey: key)
        }
    }
}
