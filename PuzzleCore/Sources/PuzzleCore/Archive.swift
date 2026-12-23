import Foundation

/// How the player browses the daily archive.
public enum ArchiveBrowse: String, CaseIterable, Codable, Hashable, Sendable {
    /// Day by day, grouped into months: open a day, then pick its puzzles.
    case byDate
    /// Puzzle by puzzle: open one type, then pick any day's daily of it.
    case byPuzzle
}

extension DayKey {
    /// Archive cells use Gregorian civil days; keep labels on that same calendar while
    /// retaining the player's localized date order and time zone.
    public func archiveDateTitle(template: String, locale: Locale = .current,
                                 timeZone: TimeZone = .current) -> String {
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = civil
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date(calendar: civil))
    }
}

/// One calendar month of the archive, newest day first.
public struct ArchiveMonth: Hashable, Sendable, Identifiable {
    public let year: Int
    public let month: Int
    public let days: [DayKey]

    public var id: String { String(format: "%04d-%02d", year, month) }

    /// The first day of the month, for formatting the month's name.
    public var firstDay: DayKey { DayKey(year: year, month: month, day: 1) }
}

/// What the player has solved of one puzzle type across the archive.
public struct ArchiveKindProgress: Hashable, Sendable {
    /// Days whose daily of this type is solved.
    public let solved: Int
    /// Days whose daily of this type the player can open now.
    public let playable: Int
    /// Every day in the archive.
    public let total: Int
}

extension AccessPolicy {
    /// The archive grouped by month, newest month and newest day first.
    public func archiveMonths(today: DayKey) -> [ArchiveMonth] {
        var months: [ArchiveMonth] = []
        var current: [DayKey] = []
        for day in archiveDays(today: today) {
            if let first = current.first, first.year != day.year || first.month != day.month {
                months.append(ArchiveMonth(year: first.year, month: first.month, days: current))
                current = []
            }
            current.append(day)
        }
        if let first = current.first {
            months.append(ArchiveMonth(year: first.year, month: first.month, days: current))
        }
        return months
    }

    /// Progress on one puzzle type across the archive days where it is in the player's own
    /// ladder (`DailyChallenge.archiveTier`). `solved` says which types were solved on a day at
    /// a tier (the player's saved dailies).
    public func archiveProgress(of kind: PuzzleKind, today: DayKey, player: UInt64,
                                solved: (DayKey, Difficulty) -> Set<PuzzleKind>) -> ArchiveKindProgress {
        let days = archiveDays(of: kind, today: today, player: player)
        return ArchiveKindProgress(
            solved: days.filter { day in
                DailyChallenge.archiveTier(of: kind, on: day, player: player).map { solved(day, $0).contains(kind) } ?? false
            }.count,
            playable: days.filter { access(toDaily: $0, today: today).isPlayable }.count,
            total: days.count
        )
    }

    /// Archive days, newest first, where `kind` is in one of the player's daily sets.
    public func archiveDays(of kind: PuzzleKind, today: DayKey, player: UInt64) -> [DayKey] {
        archiveDays(today: today).filter { DailyChallenge.archiveTier(of: kind, on: $0, player: player) != nil }
    }

    /// `archiveMonths`, keeping only days where `kind` is in one of the player's daily sets (and
    /// months that still have a day).
    public func archiveMonths(of kind: PuzzleKind, today: DayKey, player: UInt64) -> [ArchiveMonth] {
        archiveMonths(today: today).compactMap { month in
            let days = month.days.filter { DailyChallenge.archiveTier(of: kind, on: $0, player: player) != nil }
            return days.isEmpty ? nil : ArchiveMonth(year: month.year, month: month.month, days: days)
        }
    }
}

/// One month as a wall calendar: its days laid out in weeks. Platform-neutral, so the app and
/// any port draw the same grid.
public struct CalendarMonth: Hashable, Sendable, Identifiable, Comparable {
    public let year: Int
    public let month: Int

    public init(year: Int, month: Int) {
        // Normalise month overflow, so `adding(months:)` can step across years.
        let index = year * 12 + (month - 1)
        self.year = index >= 0 ? index / 12 : (index - 11) / 12
        self.month = index - self.year * 12 + 1
    }

    public init(containing day: DayKey) {
        self.init(year: day.year, month: day.month)
    }

    public var id: String { String(format: "%04d-%02d", year, month) }

    public var firstDay: DayKey { DayKey(year: year, month: month, day: 1) }

    public var dayCount: Int { firstDay.days(to: adding(months: 1).firstDay) }

    public var days: [DayKey] { (0..<dayCount).map { firstDay.offset(by: $0) } }

    public func adding(months n: Int) -> CalendarMonth {
        CalendarMonth(year: year, month: month + n)
    }

    public func contains(_ day: DayKey) -> Bool { day.year == year && day.month == month }

    /// The month in rows of seven, starting on `firstWeekday` (as `Calendar.firstWeekday`:
    /// 1 is Sunday, 2 Monday … 7 Saturday). `nil` fills the cells before the 1st and after the
    /// last day, so every row is full.
    public func grid(firstWeekday: Int) -> [DayKey?] {
        // isoWeekday: Monday 1 … Sunday 7. As Calendar's numbering: Sunday 1 … Saturday 7.
        let weekday = firstDay.isoWeekday % 7 + 1
        let first = (1...7).contains(firstWeekday) ? firstWeekday : 1
        let leading = (weekday - first + 7) % 7
        let cells: [DayKey?] = Array(repeating: nil, count: leading) + days.map { $0 }
        let trailing = (7 - cells.count % 7) % 7
        return cells + Array(repeating: nil, count: trailing)
    }

    public static func < (a: CalendarMonth, b: CalendarMonth) -> Bool { (a.year, a.month) < (b.year, b.month) }
}

extension AccessPolicy {
    /// Every month the archive touches, oldest first: launch day's month to today's. Empty
    /// before launch.
    public func calendarMonths(today: DayKey) -> [CalendarMonth] {
        guard today >= rules.launchDay else { return [] }
        let last = CalendarMonth(containing: today)
        var months = [CalendarMonth(containing: rules.launchDay)]
        while let current = months.last, current < last { months.append(current.adding(months: 1)) }
        return months
    }

    /// Whether a calendar day has daily challenges at all: launch day to today.
    public func isArchiveDay(_ day: DayKey, today: DayKey) -> Bool {
        day >= rules.launchDay && day <= today
    }
}
