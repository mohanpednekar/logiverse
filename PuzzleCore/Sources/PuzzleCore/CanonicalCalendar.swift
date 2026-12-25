import Foundation

/// An account's first approved canonical calendar is pinned. Device travel or a wall-clock
/// change must not reopen a competitive day. Native observations supply server dates.
public struct CanonicalCalendar: Sendable {
    /// Game Center recurring boards have one global occurrence. Canonical
    /// League dates use UTC; the player's pinned civil calendar is for Daily.
    public static let globalLeague = CanonicalCalendar(timeZoneID: "Etc/UTC")!
    public static let leagueCalendarVersion = 1
    public let timeZoneID: String
    public init?(timeZoneID: String) {
        guard TimeZone(identifier: timeZoneID) != nil else { return nil }
        self.timeZoneID = timeZoneID
    }
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: timeZoneID)!
        return value
    }
    public func day(at date: Date) -> DayKey { DayKey(date: date, calendar: calendar) }
    public func boundary(of day: DayKey) -> Date { day.date(calendar: calendar) }
}

/// Stable, account-scoped identities for the canonical league ledger. Rules version and
/// rank are part of the attempt, not inferred from the player's later league.
public extension LeagueAttempt {
    var canonicalIdentity: String {
        if let weekly = scored?.weekly { return weekly.identity }
        let key = "\(day.description):\(version.rawValue):\(league?.rawValue ?? 0):\(number)"
        return scored.map { key + ":\($0.playerKey)" } ?? key
    }
}

/// A canonical score statement, not a claim that Game Center accepted a ranking. Only the
/// best current absolute total per week needs mirroring after the matching Apple occurrence
/// and leaderboard have been verified. Retrying the same total cannot add points.
public struct CanonicalLeagueScore: Codable, Equatable, Sendable {
    public let week: LeagueWeek
    public let league: League
    public let version: LeagueRulesVersion
    public let seconds: Int
    /// Older dormant drafts excluded days before a player joined, making global
    /// rankings incomparable. Missing basis is legacy and must never be mirrored.
    public let basis: Int?
    public static let fullWeekBasis = 2
    public init(week: LeagueWeek, league: League, version: LeagueRulesVersion, seconds: Int) {
        self.week = week
        self.league = league
        self.version = version
        self.seconds = seconds
        self.basis = Self.fullWeekBasis
    }
    public var identity: String {
        let key = "\(week.monday.description):\(version.rawValue):\(league.rawValue):\(seconds)"
        return basis == Self.fullWeekBasis ? "full-week:" + key : key
    }
}
