import Foundation

/// What the daily ladder earns. None of it changes play, and it's the same with or without Plus.
/// - A day's streak star: clearing a whole tier of the player's own five (usually Lunar).
/// - Constellations: every `starsPerConstellation` streak stars in a row join into one.
/// - The tier reward: clearing three tiers in one day (15 puzzles).
/// - Bigger things from rewards on consecutive days: seven tier rewards in a row join into a
///   Galaxy, seven full clears into a Superbubble, as seven stars make a constellation.
/// - The full-clear reward: clearing all five tiers in one day (25 puzzles; the top two tiers
///   need Plus, so it's a Plus look, never an edge).
public enum DailyRewards {
    /// The name players see for clearing three tiers in a day. Change it here only.
    public static let tierReward = "Nebula"
    public static let tierRewardPlural = "Nebulae"

    /// The name players see for clearing every tier in a day.
    public static let fullClearReward = "Supernova"
    public static let fullClearRewardPlural = "Supernovae"

    /// What `starsPerConstellation` tier rewards in a row form.
    public static let tierRewardGroup = "Galaxy"
    public static let tierRewardGroupPlural = "Galaxies"

    /// What `starsPerConstellation` full clears in a row form.
    public static let fullClearGroup = "Superbubble"
    public static let fullClearGroupPlural = "Superbubbles"

    /// Streak stars in a row that make one constellation (and tier rewards a Galaxy, and full
    /// clears a Superbubble).
    public static let starsPerConstellation = 7

    /// Ad-free Galactic or Cosmic attempts a free player gets each day for their streak: one at
    /// 7 days, two at 30, three at 100, five at 365. A Nebula streak (days in a row earning a
    /// Nebula) adds the same again for the milestones it reaches, so a year of both gives ten a
    /// day. Nothing grows past 365 days, though the streaks keep counting. They reset at local
    /// midnight, don't carry over, and are separate from the token bank (`TokenBank`).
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
        return perk(starStreak) + perk(nebulaStreak)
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
        groups(of: stars)
    }

    /// Every full block of `starsPerConstellation` consecutive days, oldest first: what makes a
    /// constellation of stars, a Galaxy of tier rewards or a Superbubble of full clears.
    public static func groups(of days: [DayKey]) -> [[DayKey]] {
        weeks(of: days).filter { $0.count == starsPerConstellation }
    }

    /// Whether earning `day` finished one more group among `days` (which include it).
    public static func completesGroup(_ day: DayKey, among days: Set<DayKey>) -> Bool {
        days.contains(day) && groups(of: Array(days)).count > groups(of: Array(days.subtracting([day]))).count
    }

    /// Days split into runs of consecutive days, each run cut into blocks of
    /// `starsPerConstellation` from its first day, oldest first. A run's last block can be short.
    public static func weeks(of days: [DayKey]) -> [[DayKey]] {
        var weeks: [[DayKey]] = []
        var previous: Int?
        for number in Set(days.map(\.dayNumber)).sorted() {
            if let previous, number == previous + 1, weeks[weeks.count - 1].count < starsPerConstellation {
                weeks[weeks.count - 1].append(DayKey(dayNumber: number))
            } else {
                weeks.append([DayKey(dayNumber: number)])
            }
            previous = number
        }
        return weeks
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

    /// Another player's sky as it was shared. Anyone can write what's in a shared record, so it
    /// is checked: nil if it's too large or holds anything that isn't a day of this game.
    public init?(shared data: Data) {
        guard data.count <= Self.sharedByteLimit,
              let decoded = try? JSONDecoder().decode(PublicSky.self, from: data) else { return nil }
        let all = [decoded.stars, decoded.nebulae, decoded.supernovae]
        guard all.allSatisfy({ days in
            days.count <= Self.sharedDayLimit && days.allSatisfy {
                (2026...2100).contains($0.year) && (1...12).contains($0.month) && (1...31).contains($0.day)
            }
        }) else { return nil }
        self.init(stars: Array(Set(decoded.stars)), nebulae: Array(Set(decoded.nebulae)),
                  supernovae: Array(Set(decoded.supernovae)))
    }

    static let sharedByteLimit = 500_000
    /// Ten years of each reward.
    static let sharedDayLimit = 3660

    public var constellations: [[DayKey]] { DailyRewards.constellationGroups(stars: stars) }

    /// The days of each Galaxy and of each Superbubble, oldest first.
    public var galaxies: [[DayKey]] { DailyRewards.groups(of: nebulae) }
    public var starbursts: [[DayKey]] { DailyRewards.groups(of: supernovae) }

    /// A made-up sky for testing: `days` stars in a row ending on `last`, a Nebula on about two
    /// days in five and a Supernova about once in three weeks, always on a Nebula day. The
    /// second week, and every eighth after it, has all of both, for a Galaxy and a Superbubble.
    /// Dev mode and UI tests use it.
    public static func sample(days: Int, endingOn last: DayKey) -> PublicSky {
        let stars = (0..<max(days, 0)).map { last.offset(by: -$0) }
        func every(_ n: Int, _ day: DayKey) -> Bool { (day.dayNumber * 7) % n == 0 }
        let first = last.offset(by: 1 - days).dayNumber
        func isPerfect(_ day: DayKey) -> Bool { ((day.dayNumber - first) / 7) % 8 == 1 }
        let supernovae = stars.filter { every(23, $0) || isPerfect($0) }
        let nebulae = stars.filter { (day: DayKey) in (day.dayNumber * 7) % 5 < 2 || every(23, day) || isPerfect(day) }
        return PublicSky(stars: stars, nebulae: nebulae, supernovae: supernovae)
    }
}
