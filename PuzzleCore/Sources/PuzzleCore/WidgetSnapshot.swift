import Foundation

// What the app hands its widgets: the few numbers they can't work out themselves. A widget
// outlives the day the app last ran on, so `today(on:)` carries the numbers forward.

public struct WidgetSnapshot: Codable, Hashable, Sendable {
    /// The day the numbers below are for.
    public var day: DayKey
    public var playerSeed: UInt64
    /// The daily level Today opens on, and the types of its set solved so far.
    public var level: Difficulty
    public var solved: Set<PuzzleKind>
    public var streak: Int
    public var freezes: Int
    /// Whether `day` already counts toward the streak.
    public var dayDone: Bool
    /// The level a later day opens on: higher for a player whose purchase pre-clears the first ones.
    public var newDayLevel: Difficulty

    public init(day: DayKey, playerSeed: UInt64, level: Difficulty, solved: Set<PuzzleKind>,
                streak: Int, freezes: Int, dayDone: Bool,
                newDayLevel: Difficulty = DailyChallenge.tiers[0]) {
        self.day = day
        self.playerSeed = playerSeed
        self.level = level
        self.solved = solved
        self.streak = streak
        self.freezes = freezes
        self.dayDone = dayDone
        self.newDayLevel = newDayLevel
    }

    public struct Today: Hashable, Sendable {
        public var day: DayKey
        public var level: Difficulty
        /// The player's five for the level, in the order Today shows them.
        public var puzzles: [PuzzleKind]
        public var solved: Set<PuzzleKind>
        public var streak: Int
        public var dayDone: Bool

        /// The first puzzle still to solve.
        public var next: PuzzleKind? { puzzles.first { !solved.contains($0) } }
    }

    /// The snapshot as it reads on `now`. A later day starts again at `newDayLevel`, and the
    /// streak holds only while freezes cover every day missed since (as `Streak.summary` does).
    public func today(on now: DayKey) -> Today {
        let passed = day.days(to: now)
        guard passed > 0 else {
            let set = DailyChallenge.kinds(on: day, tier: level, player: playerSeed)
            return Today(day: day, level: level, puzzles: set, solved: solved.intersection(set),
                         streak: streak, dayDone: dayDone)
        }
        let missed = dayDone ? passed - 1 : passed
        return Today(day: now, level: newDayLevel,
                     puzzles: DailyChallenge.kinds(on: now, tier: newDayLevel, player: playerSeed),
                     solved: [], streak: missed <= freezes ? streak : 0, dayDone: false)
    }
}
