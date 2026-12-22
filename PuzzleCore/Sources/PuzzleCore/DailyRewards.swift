import Foundation

/// What the daily ladder earns. None of it changes play, and it's the same with or without Plus.
/// - A day's streak star: clearing a whole tier of the player's own five (usually Lunar).
/// - Constellations: every `starsPerConstellation` streak stars in a row join into one.
/// - The tier reward: clearing three tiers in one day (15 puzzles).
/// - The full-clear reward: clearing all five tiers in one day (25 puzzles; the top two tiers
///   need Plus, so it's a Plus look, never an edge).
public enum DailyRewards {
    /// The name players see for clearing three tiers in a day. Change it here only.
    public static let tierReward = "Nebula"
    public static let tierRewardPlural = "Nebulae"

    /// The name players see for clearing every tier in a day.
    public static let fullClearReward = "Supernova"
    public static let fullClearRewardPlural = "Supernovae"

    /// Streak stars in a row that make one constellation.
    public static let starsPerConstellation = 7

    /// Ad-free Galactic or Cosmic attempts a free player gets each day for their streak: one at
    /// 7 days, two at 30, three at 100, five at 365. A Nebula streak (days in a row earning a
    /// Nebula) adds one more for each of the same milestones it reaches (7, 30, 100, 365: up to
    /// four), and drops off on the first day without a Nebula. They reset at local midnight, don't carry over, and are separate from
    /// the ad bank (`AdCharges`).
    public static func freeAttempts(starStreak: Int, nebulaStreak: Int) -> Int {
        func perk(_ days: Int) -> Int {
            switch days {
            case 365...: 5
            case 100...: 3
            case 30...: 2
            case 7...: 1
            default: 0
            }
        }
        let nebulaBonus = [7, 30, 100, 365].filter { nebulaStreak >= $0 }.count
        return perk(starStreak) + nebulaBonus
    }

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
    public static func constellations(stars: [DayKey]) -> Int { constellationGroups(stars: stars).count }

    /// The stars of each constellation, oldest first: every full block of
    /// `starsPerConstellation` consecutive days within a run.
    public static func constellationGroups(stars: [DayKey]) -> [[DayKey]] {
        let days = Set(stars.map(\.dayNumber)).sorted()
        var groups: [[DayKey]] = []
        var current: [DayKey] = []
        var previous: Int?
        for day in days {
            if previous.map({ day != $0 + 1 }) ?? false { current = [] }
            current.append(DayKey(dayNumber: day))
            if current.count == starsPerConstellation {
                groups.append(current)
                current = []
            }
            previous = day
        }
        return groups
    }
}

/// What a player's sky shows: everything the daily ladder earned them. It is all looks, the
/// same with or without Plus, and the shape that gets published for other players to see.
public struct PublicSky: Codable, Hashable, Sendable {
    /// Days with a streak star, oldest first.
    public var stars: [DayKey]
    /// Days that earned a Nebula (three tiers cleared).
    public var nebulae: [DayKey]
    /// Days that earned a Supernova (every tier cleared).
    public var supernovae: [DayKey]

    public init(stars: [DayKey], nebulae: [DayKey], supernovae: [DayKey]) {
        self.stars = stars.sorted()
        self.nebulae = nebulae.sorted()
        self.supernovae = supernovae.sorted()
    }

    public var constellations: [[DayKey]] { DailyRewards.constellationGroups(stars: stars) }

    /// Where a day's star sits in the sky, in 0..<1 on each axis. The same day always lands in
    /// the same place, on every device, so a sky looks the same to everyone who views it.
    public static func position(of day: DayKey) -> (x: Double, y: Double) {
        var rng = SeededRandom(seed: Seeds.combine(Seeds.code(for: "sky"), UInt64(bitPattern: Int64(day.dayNumber))))
        return (0.06 + rng.unit() * 0.88, 0.06 + rng.unit() * 0.88)
    }
}
