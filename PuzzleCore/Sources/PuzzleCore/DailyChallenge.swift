import Foundation

/// A Gregorian civil day, independent of time zone once constructed.
/// Local time zone controls the day boundary; the device calendar/locale does
/// not change the puzzle seed for that same civil date.
public struct DayKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar = .current) {
        let c = Self.gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 2026, month: c.month ?? 1, day: c.day ?? 1)
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    public func date(calendar: Calendar = .current) -> Date {
        Self.gregorian(in: calendar.timeZone).date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    public func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        let civil = Self.gregorian(in: calendar.timeZone)
        return DayKey(date: civil.date(byAdding: .day, value: days, to: date(calendar: civil)) ?? Date(), calendar: civil)
    }

    /// Days since 1970-01-01 (proleptic Gregorian, civil-from-days inverse). Lets day
    /// arithmetic run without a calendar, the same on every platform.
    public var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The civil day `dayNumber` days after 1970-01-01.
    public init(dayNumber: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(year: yoe + era * 400 + (m <= 2 ? 1 : 0), month: m, day: d)
    }

    /// Whole days from `self` to `other` (positive when `other` is later).
    public func days(to other: DayKey) -> Int { other.dayNumber - dayNumber }

    /// The day `n` days later (earlier when negative), without a calendar.
    public func offset(by n: Int) -> DayKey { DayKey(dayNumber: dayNumber + n) }

    /// ISO weekday, Monday = 1 ... Sunday = 7 (1970-01-01 was a Thursday).
    public var isoWeekday: Int {
        ((dayNumber % 7 + 7) % 7 + 3) % 7 + 1
    }
}

public enum DailyChallenge {
    /// The day's ladder, one tier per level from Lunar to Cosmic: every player starts on the
    /// Lunar set, and solving all of a set opens the next, harder one. Which tiers need Plus is
    /// up to `AccessPolicy` (today Galactic and Cosmic); the rest are free forever.
    public static let tiers: [Difficulty] = Difficulty.allCases

    /// How many puzzles each tier's set holds.
    public static let setSize = 5

    /// The first day of the ladder rules: from here a streak day needs a whole tier cleared.
    /// Days before it keep the old rule (any one daily solved), so streaks, milestones and keys
    /// earned then are never taken back.
    public static let ladderStart = DayKey(year: 2026, month: 12, day: 23)

    /// The pools that daily sets are drawn from, by the first day each applied, oldest first.
    /// A pool is a frozen list, not `PuzzleKind.allCases`, so adding a puzzle type never
    /// reshuffles a day anyone may have played: give the new type a new entry starting on a
    /// day nobody has played yet. `DailySetTests` pins past sets and checks the newest pool.
    public static let poolHistory: [(from: DayKey, pool: [PuzzleKind])] = [
        (DayKey(year: 2026, month: 1, day: 1), [
            .sudoku, .futoshiki, .takuzu, .nonogram, .latinSquare, .magicSquare, .maze,
            .pegSolitaire, .shapeFit, .sowing, .queens, .mapColouring, .knightsTour,
            .storehouseSowing, .towerOfHanoi, .waterJugs, .skyscrapers, .kropki, .jigsawSudoku,
            .sumCages, .cageMath, .lightUp, .loneNumbers,
        ]),
    ]

    /// The pool a day's sets are drawn from.
    public static func pool(on day: DayKey) -> [PuzzleKind] {
        (poolHistory.last { $0.from <= day } ?? poolHistory[0]).pool
    }

    /// The puzzle types one player gets in a tier of a day's ladder: `setSize` types picked at
    /// random from the day's pool with the player's own seed, listed in pool order. Players can
    /// get different picks, but a type's puzzle on a day and tier is the same for everyone
    /// (`puzzle(for:day:tier:)`). The pick never changes for that player and day.
    public static func kinds(on day: DayKey, tier: Difficulty = tiers[0], player: UInt64) -> [PuzzleKind] {
        let pool = pool(on: day)
        guard pool.count > setSize else { return pool }
        var rng = SeededRandom(seed: Seeds.combine(Seeds.code(for: "daily-set"), UInt64(day.year),
                                                   UInt64(day.month), UInt64(day.day), Seeds.code(for: tier), player))
        let picked = Set(rng.shuffled(pool).prefix(setSize))
        return pool.filter(picked.contains)
    }

    /// The rest of a tier's pool for a player: extras that Plus players can play once they
    /// clear their set. They earn nothing and don't count toward the ladder.
    public static func extras(on day: DayKey, tier: Difficulty, player: UInt64) -> [PuzzleKind] {
        let mine = Set(kinds(on: day, tier: tier, player: player))
        return pool(on: day).filter { !mine.contains($0) }
    }

    /// The lowest tier of a day's ladder whose set for this player holds `kind`, where the
    /// archive's by-puzzle view plays it. Nil when none of the player's sets that day has it.
    public static func archiveTier(of kind: PuzzleKind, on day: DayKey, player: UInt64) -> Difficulty? {
        tiers.first { kinds(on: day, tier: $0, player: player).contains(kind) }
    }

    /// Clearing a level's set on this many days in a row lets a player start at the next level
    /// on any later day, without clearing the one below first.
    public static let masteryRun = 3

    /// The levels a player has mastered: cleared on `masteryRun` days in a row at some point.
    /// Mastery is kept for good, so starting higher never takes it away.
    public static func masteredTiers(clearedDays: (Difficulty) -> Set<DayKey>) -> Set<Difficulty> {
        Set(tiers.filter { tier in
            let days = clearedDays(tier).map(\.dayNumber).sorted()
            var run = 0
            var previous: Int?
            for day in days {
                run = previous.map { day == $0 + 1 } == true ? run + 1 : 1
                if run >= masteryRun { return true }
                previous = day
            }
            return false
        })
    }

    /// The tiers open to a player on a day: the first, then each one after a tier that is either
    /// cleared that day or mastered. `cleared` says whether the player cleared a tier's set that
    /// day. Whether a tier needs Plus is up to `AccessPolicy`.
    public static func openTiers(mastered: Set<Difficulty> = [], cleared: (Difficulty) -> Bool) -> [Difficulty] {
        var open = [tiers[0]]
        for (tier, next) in zip(tiers, tiers.dropFirst()) {
            guard cleared(tier) || mastered.contains(tier) else { break }
            open.append(next)
        }
        return open
    }

    /// Where a player goes from a level they just cleared: the next open one up still to clear,
    /// else the lowest one still to clear. Nil after the top level, or once every level is
    /// cleared: the ladder ends there.
    public static func next(after level: Difficulty, open: [Difficulty], cleared: (Difficulty) -> Bool) -> Difficulty? {
        if let up = open.first(where: { $0 > level && !cleared($0) }) { return up }
        if level == tiers.last { return nil }
        return open.first { !cleared($0) }
    }

    public static func seed(for kind: PuzzleKind, day: DayKey) -> UInt64 {
        Seeds.combine(Seeds.code(for: kind), UInt64(day.year), UInt64(day.month), UInt64(day.day))
    }

    /// The same puzzle for everyone on a given day and tier, forever. Past days are rebuilt
    /// from their date rather than stored, so a day keeps the generator version it was first
    /// played with (see `generatorVersion(on:)`), and `DailyPinTests` fails if any past puzzle
    /// changes. The seed doesn't depend on the tier, so the Solar (`easy`) puzzles of the first
    /// days, when every daily was that level, are the ones players already solved.
    public static func puzzle(for kind: PuzzleKind, day: DayKey, tier: Difficulty = tiers[0]) -> Puzzle {
        PuzzleGenerator.generate(kind: kind, difficulty: tier, seed: seed(for: kind, day: day),
                                 version: generatorVersion(on: day))
    }

    /// Generator versions by the first day they made dailies, oldest first. When a change to a
    /// generator would alter puzzles already played, keep the old code reachable under its
    /// version, add a new entry here starting the next unplayed day, and bump
    /// `PuzzleGenerator.currentVersion`.
    public static let generatorHistory: [(from: DayKey, version: Int)] = [
        (DayKey(year: 2026, month: 1, day: 1), 1),
    ]

    /// The generator version that builds a day's dailies.
    public static func generatorVersion(on day: DayKey) -> Int {
        generatorHistory.last { $0.from <= day }?.version ?? generatorHistory[0].version
    }
}
