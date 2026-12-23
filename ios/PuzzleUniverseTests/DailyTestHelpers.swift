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

extension GameModel {
    /// Makes one move on a number puzzle: the right value in the first open cell.
    func enterOneRightNumber() {
        guard let puzzle, let cell = (0..<puzzle.cellCount).first(where: { puzzle.givens[$0] == nil && session?.entries[$0] == nil }) else { return }
        tap(cell)
        enter(puzzle.solution[cell])
    }
}
