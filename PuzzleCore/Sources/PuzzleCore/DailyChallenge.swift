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
    /// The puzzle types in a day's daily set. Every type today; the archive reads a day's set
    /// only through here, so a smaller daily set changes this one place.
    public static func kinds(on day: DayKey) -> [PuzzleKind] {
        PuzzleKind.allCases
    }

    /// Difficulty ramps through the week: easy early, hard at the weekend.
    public static func difficulty(for day: DayKey) -> Difficulty {
        switch day.isoWeekday {
        case 1, 2: .easy
        case 3, 4, 5: .medium
        default: .hard
        }
    }

    public static func seed(for kind: PuzzleKind, day: DayKey) -> UInt64 {
        Seeds.combine(Seeds.code(for: kind), UInt64(day.year), UInt64(day.month), UInt64(day.day))
    }

    /// The same puzzle for everyone on a given day, forever. Past days are rebuilt from their
    /// date rather than stored, so a day keeps the generator version it was first played with
    /// (see `generatorVersion(on:)`), and `DailyPinTests` fails if any past puzzle changes.
    public static func puzzle(for kind: PuzzleKind, day: DayKey) -> Puzzle {
        PuzzleGenerator.generate(kind: kind, difficulty: difficulty(for: day), seed: seed(for: kind, day: day),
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
