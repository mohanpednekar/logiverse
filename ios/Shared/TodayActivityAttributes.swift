import ActivityKit
import PuzzleCore

/// The Live Activity for a daily puzzle in progress. It holds no running clock: a game pauses
/// when it leaves the screen, and clocks never start by themselves, so it shows time played.
struct TodayActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var kind: PuzzleKind
        var level: Difficulty
        var seconds: Int
        var isSolved: Bool
        /// Puzzles solved of the level's set, and the streak.
        var solved: Int
        var streak: Int
    }

    var day: DayKey
}
