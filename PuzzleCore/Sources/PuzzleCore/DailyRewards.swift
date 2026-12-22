import Foundation

/// What the daily ladder earns. None of it changes play, and it's the same with or without Plus.
/// - A day's streak star: clearing a whole tier of the player's own five (usually Lunar).
/// - Constellations: every `starsPerConstellation` streak stars in a row join into one.
/// - The tier reward: clearing three tiers in one day (15 puzzles).
/// - The full-clear reward: clearing all five tiers in one day (25 puzzles; the top two tiers
///   need Plus, so it's a Plus look, never an edge).
public enum DailyRewards {
    /// The name players see for clearing three tiers in a day. A placeholder until the owner
    /// picks one; change it here only.
    public static let tierReward = "Nebula"
    public static let tierRewardPlural = "Nebulae"

    /// The name players see for clearing every tier in a day. A placeholder too.
    public static let fullClearReward = "Eclipse"
    public static let fullClearRewardPlural = "Eclipses"

    /// Streak stars in a row that make one constellation.
    public static let starsPerConstellation = 7

    /// The longest run of consecutive days in `days`, ending on `last` or the day before it
    /// (today may still be in progress), or 0.
    public static func currentRun(of days: Set<DayKey>, through last: DayKey) -> Int {
        var day = days.contains(last) ? last : last.offset(by: -1)
        var run = 0
        while days.contains(day) {
            run += 1
            day = day.offset(by: -1)
        }
        return run
    }

    /// Constellations in a list of streak days: each run of consecutive days makes one for every
    /// `starsPerConstellation` days in it.
    public static func constellations(stars: [DayKey]) -> Int {
        let days = Set(stars.map(\.dayNumber)).sorted()
        var total = 0
        var run = 0
        var previous: Int?
        for day in days {
            run = previous.map { day == $0 + 1 } == true ? run + 1 : 1
            if run % starsPerConstellation == 0 { total += 1 }
            previous = day
        }
        return total
    }
}
