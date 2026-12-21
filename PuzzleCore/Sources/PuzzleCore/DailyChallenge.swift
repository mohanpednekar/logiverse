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

    /// ISO weekday, Monday = 1 ... Sunday = 7 (Zeller-free, via day count).
    public var isoWeekday: Int {
        // Days since 1970-01-01 (a Thursday) using a civil-from-days inverse.
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146_097 + doe - 719_468
        return ((days % 7 + 7) % 7 + 3) % 7 + 1
    }
}

public enum DailyChallenge {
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

    /// The same puzzle for everyone on a given day.
    public static func puzzle(for kind: PuzzleKind, day: DayKey) -> Puzzle {
        PuzzleGenerator.generate(kind: kind, difficulty: difficulty(for: day), seed: seed(for: kind, day: day))
    }
}
