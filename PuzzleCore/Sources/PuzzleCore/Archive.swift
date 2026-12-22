import Foundation

/// How the player browses the daily archive.
public enum ArchiveBrowse: String, CaseIterable, Codable, Hashable, Sendable {
    /// Day by day, grouped into months: open a day, then pick its puzzles.
    case byDate
    /// Puzzle by puzzle: open one type, then pick any day's daily of it.
    case byPuzzle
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
