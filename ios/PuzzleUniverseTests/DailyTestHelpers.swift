import Foundation
import PuzzleCore
@testable import PuzzleUniverse

extension ProgressStore {
    /// Solves every puzzle of the player's own set in one tier of a day, as if played that day.
    @MainActor
    func clearDailySet(_ day: DayKey, tier: Difficulty = DailyChallenge.tiers[0]) {
        for kind in dailyKinds(day, tier: tier) {
            recordSolve(.finished(DailyChallenge.puzzle(for: kind, day: day, tier: tier), dailyDay: day))
        }
    }
}
