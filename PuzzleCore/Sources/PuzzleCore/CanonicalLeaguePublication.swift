import Foundation

/// Each saved rules/rank identity has its own configured provider board. A single
/// generic leaderboard cannot fairly mix leagues with different puzzle difficulty.
public struct CanonicalLeagueBoardMap: Sendable {
    private let boards: [String: String]
    public init?(boards: [String: String]) {
        let valid = Set([LeagueRulesVersion.classic, .expanded].flatMap { version in
            version.order.map { Self.key(version: version, league: $0) }
        })
        guard !boards.isEmpty, Set(boards.keys).isSubset(of: valid),
              boards.values.allSatisfy({ !$0.isEmpty && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) }),
              Set(boards.values).count == boards.count else { return nil }
        self.boards = boards
    }
    public static func key(version: LeagueRulesVersion, league: League) -> String {
        "\(version.rawValue):\(league.rawValue)"
    }
    public func board(for score: CanonicalLeagueScore) -> String? {
        boards[Self.key(version: score.version, league: score.league)]
    }
}

public struct CanonicalLeagueOccurrence: Equatable, Sendable {
    public let boardID: String
    public let start: Date
    public let end: Date
    public init(boardID: String, start: Date, end: Date) {
        self.boardID = boardID
        self.start = start
        self.end = end
    }
}

public struct CanonicalLeagueProviderEntry: Equatable, Sendable {
    public let player: String
    public let seconds: Int
    public let context: Int
    public let date: Date
    public let rank: Int
    public let participants: Int
    public init(player: String, seconds: Int, context: Int, date: Date, rank: Int, participants: Int) {
        self.player = player
        self.seconds = seconds
        self.context = context
        self.date = date
        self.rank = rank
        self.participants = participants
    }
}

/// The provider is only a mirror of confirmed absolute scores. Context pins a
/// league/version/week; neither a local candidate nor an unrelated recurrence
/// can produce a publishable request. It is not a server anti-cheat proof.
public struct CanonicalLeaguePublication: Sendable {
    public enum Decision: Equatable, Sendable { case submit, confirmed, refuse }
    public let score: CanonicalLeagueScore
    public let scope: CanonicalScope
    public let occurrence: CanonicalLeagueOccurrence
    public let context: Int

    public init?(score: CanonicalLeagueScore, scope: CanonicalScope,
                 calendar: CanonicalCalendar, map: CanonicalLeagueBoardMap) {
        guard scope.isValid, scope.environment == .internalTest,
              calendar.timeZoneID == CanonicalCalendar.globalLeague.timeZoneID,
              score.basis == CanonicalLeagueScore.fullWeekBasis,
              score.version.order.contains(score.league),
              score.week.monday.year >= 1970, score.week.monday.year < 10_000,
              (1...12).contains(score.week.monday.month), (1...31).contains(score.week.monday.day),
              DayKey(dayNumber: score.week.monday.dayNumber) == score.week.monday,
              score.week.monday.isoWeekday == 1,
              (0...Int(7 * LeagueRules.dayCapSeconds)).contains(score.seconds),
              let board = map.board(for: score) else { return nil }
        let start = calendar.boundary(of: score.week.monday)
        let end = calendar.boundary(of: score.week.next.monday)
        guard start < end, calendar.day(at: start) == score.week.monday,
              calendar.day(at: end) == score.week.next.monday else { return nil }
        self.score = score
        self.scope = scope
        occurrence = .init(boardID: board, start: start, end: end)
        context = score.week.monday.dayNumber * 256 + score.version.rawValue * 16 + score.league.rawValue
    }

    /// An exact Apple occurrence must match the global UTC League boundaries.
    /// A local Daily calendar cannot define a separate competitive occurrence.
    public func accepts(_ observed: CanonicalLeagueOccurrence, at date: Date) -> Bool {
        observed == occurrence && date >= occurrence.start && date < occurrence.end
    }

    /// Recovery reads the player's actual entry before retrying the same absolute
    /// number. Lower remote totals or another scope/context are never overwritten.
    public func decision(for entry: CanonicalLeagueProviderEntry?) -> Decision {
        guard let entry else { return .submit }
        guard entry.player == scope.gamePlayer, entry.context == context,
              entry.date >= occurrence.start, entry.date < occurrence.end,
              entry.rank > 0, entry.rank <= entry.participants,
              (0...Int(7 * LeagueRules.dayCapSeconds)).contains(entry.seconds) else { return .refuse }
        if entry.seconds == score.seconds { return .confirmed }
        return entry.seconds > score.seconds ? .submit : .refuse
    }

    /// The caller must load the actual closed occurrence and exact local entry,
    /// not a current board, synthetic field, or stale/cached rank. This validates
    /// a read-only standing; membership/group settlement policy is a separate decision.
    public func verifiesClosedStanding(_ entry: CanonicalLeagueProviderEntry,
                                       observed: CanonicalLeagueOccurrence, at date: Date) -> Bool {
        observed == occurrence && date >= occurrence.end && decision(for: entry) == .confirmed
    }
}
