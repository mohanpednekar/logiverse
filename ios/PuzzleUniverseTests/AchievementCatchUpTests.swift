import PuzzleCore
import XCTest
@testable import PuzzleUniverse

final class AchievementCatchUpTests: XCTestCase {
    @MainActor
    func testAllAttainableDifficultiesCatchUp() {
        // Before solves were kept by difficulty: they predate the Plus tiers.
        XCTAssertTrue(ProgressStore.hasFreeSolve(KindStats(solved: 2)))
        // Older untracked solves still count after later Expert-only ones.
        var mixed = KindStats(solved: 3)
        mixed.byDifficulty = [.expert: DifficultyStats(solved: 1)]
        XCTAssertTrue(ProgressStore.hasFreeSolve(mixed))
        // Only tracked Expert solves: nothing to count.
        var expert = KindStats(solved: 1)
        expert.byDifficulty = [.expert: DifficultyStats(solved: 1)]
        XCTAssertTrue(ProgressStore.hasFreeSolve(expert))
        var free = KindStats(solved: 1)
        free.byDifficulty = [.medium: DifficultyStats(solved: 1)]
        XCTAssertTrue(ProgressStore.hasFreeSolve(free))
        XCTAssertFalse(ProgressStore.hasFreeSolve(KindStats()))
    }
}
