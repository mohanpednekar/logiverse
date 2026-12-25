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
    public var ids: Set<String> { Set(boards.values) }
    public static func key(version: LeagueRulesVersion, league: League) -> String {
        "\(version.rawValue):\(league.rawValue)"
    }
    public func board(for score: CanonicalLeagueScore) -> String? {
        boards[Self.key(version: score.version, league: score.league)]
    }
}

public struct CanonicalLeagueOccurrence: Codable, Equatable, Sendable {
    public let boardID: String
    public let start: Date
    public let end: Date
    public init(boardID: String, start: Date, end: Date) {
        self.boardID = boardID
        self.start = start
        self.end = end
    }
}

public struct CanonicalLeagueProviderEntry: Codable, Equatable, Sendable {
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

    /// Exact closed occurrence and local-entry shape. Settlement additionally
    /// requires complete adjacent-rank evidence, no tie, and a fresh provider observation.
    /// The provider normally expires old occurrences; if it actually returns the exact
    /// matching occurrence, genuine proof always takes priority over no-contest.
    public func verifiesClosedStanding(_ entry: CanonicalLeagueProviderEntry,
                                       observed: CanonicalLeagueOccurrence, at date: Date) -> Bool {
        observed == occurrence && date.timeIntervalSinceReferenceDate.isFinite &&
            date >= occurrence.end && decision(for: entry) == .confirmed
    }

    /// Apple's documented retention is up to 30 days after expiry. Allow one
    /// extra UTC day for provider propagation; time alone never proves absence.
    public static let expiredGrace: TimeInterval = 31 * 86400
    public var noContestEligibleAt: Date { occurrence.end.addingTimeInterval(Self.expiredGrace) }

    /// Proof of the provider returning a later previous occurrence, not a blank
    /// entry, missing result, tie, network failure, or an invented standing.
    public func expiredEvidence(current: CanonicalLeagueOccurrence,
                                laterPrevious: CanonicalLeagueOccurrence,
                                at date: Date) throws -> CanonicalLeagueExpiredEvidence {
        let proof = CanonicalLeagueExpiredEvidence(scope: scope, score: score,
            current: current, laterPrevious: laterPrevious, observedAt: date)
        try proof.validate(scope: scope, score: score, map: CanonicalLeagueBoardMap(boards: [
            CanonicalLeagueBoardMap.key(version: score.version, league: score.league): occurrence.boardID
        ]), trustedDate: date)
        return proof
    }

    public func closedEvidence(_ entry: CanonicalLeagueProviderEntry, observed: CanonicalLeagueOccurrence,
                               neighbors: [CanonicalLeagueNeighbor], at date: Date) throws -> CanonicalLeagueClosedEvidence {
        let evidence = CanonicalLeagueClosedEvidence(scope: scope, score: score, occurrence: observed,
            entry: entry, neighbors: neighbors, observedAt: date)
        try evidence.validate(scope: scope, score: score, map: CanonicalLeagueBoardMap(boards: [
            CanonicalLeagueBoardMap.key(version: score.version, league: score.league): occurrence.boardID
        ]), trustedDate: date)
        return evidence
    }
}

/// Only adjacent anonymous rank/score/context/timestamp are retained; other
/// players' identities are not put in a private canonical save.
public struct CanonicalLeagueNeighbor: Codable, Equatable, Sendable {
    public let rank: Int
    public let seconds: Int
    public let context: Int
    public let date: Date
    public init(rank: Int, seconds: Int, context: Int, date: Date) {
        self.rank = rank
        self.seconds = seconds
        self.context = context
        self.date = date
    }
}

public struct CanonicalLeagueClosedEvidence: Codable, Equatable, Sendable {
    public let scope: CanonicalScope
    public let score: CanonicalLeagueScore
    public let occurrence: CanonicalLeagueOccurrence
    public let entry: CanonicalLeagueProviderEntry
    public let neighbors: [CanonicalLeagueNeighbor]
    public let observedAt: Date

    /// Validate again inside the authoritative reducer against the confirmed
    /// account, the configured board mapping and exact ledger score. The native
    /// adapter must supply these from GameKit; a modified client is not a server proof.
    public func validate(scope expected: CanonicalScope, score expectedScore: CanonicalLeagueScore,
                         map: CanonicalLeagueBoardMap?, trustedDate: Date) throws {
        guard expected == scope, expectedScore == score, let map,
              let plan = CanonicalLeaguePublication(score: expectedScore, scope: expected,
                  calendar: CanonicalCalendar.globalLeague, map: map),
              plan.verifiesClosedStanding(entry, observed: occurrence, at: observedAt),
              plan.verifiesClosedStanding(entry, observed: occurrence, at: trustedDate),
              (0.0...30.0).contains(trustedDate.timeIntervalSince(observedAt)) else {
            throw CanonicalSyncError.invalidIntent
        }
        let adjacent = (entry.rank > 1 ? [entry.rank - 1] : []) +
            (entry.rank < entry.participants ? [entry.rank + 1] : [])
        guard neighbors.count == adjacent.count,
              Set(neighbors.map(\.rank)) == Set(adjacent),
              neighbors.allSatisfy({ row in
                  row.context == plan.context && row.date >= occurrence.start && row.date < occurrence.end &&
                  (0...Int(7 * LeagueRules.dayCapSeconds)).contains(row.seconds) &&
                  (row.rank < entry.rank ? row.seconds < entry.seconds : row.seconds > entry.seconds)
              }) else { throw CanonicalSyncError.invalidIntent }
    }
}


/// A closed played week with no accessible historical placing. Separate from
/// ranked evidence: contains no player rank, population, reward or rival rows.
public struct CanonicalLeagueExpiredEvidence: Codable, Equatable, Sendable {
    public let scope: CanonicalScope
    public let score: CanonicalLeagueScore
    public let current: CanonicalLeagueOccurrence
    public let laterPrevious: CanonicalLeagueOccurrence
    public let observedAt: Date

    public func validate(scope expected: CanonicalScope, score expectedScore: CanonicalLeagueScore,
                         map: CanonicalLeagueBoardMap?, trustedDate: Date) throws {
        guard expected == scope, expectedScore == score, let map,
              let plan = CanonicalLeaguePublication(score: expectedScore, scope: expected,
                  calendar: CanonicalCalendar.globalLeague, map: map),
              observedAt.timeIntervalSinceReferenceDate.isFinite,
              trustedDate.timeIntervalSinceReferenceDate.isFinite,
              observedAt >= plan.noContestEligibleAt,
              (0.0...30.0).contains(trustedDate.timeIntervalSince(observedAt)) else {
            throw CanonicalSyncError.invalidIntent
        }
        // Both occurrences must be genuine successors on the exact weekly UTC
        // schedule. Relative integer-week offsets avoid calendar/timezone guesses.
        let duration: TimeInterval = 7 * 86400
        func validSuccessor(_ observed: CanonicalLeagueOccurrence) -> Bool {
            let offset = observed.start.timeIntervalSince(plan.occurrence.start)
            return observed.boardID == plan.occurrence.boardID && offset.isFinite &&
                offset >= duration && offset.truncatingRemainder(dividingBy: duration) == 0 &&
                observed.end == observed.start.addingTimeInterval(duration)
        }
        guard validSuccessor(current), validSuccessor(laterPrevious),
              laterPrevious.end <= current.start,
              current.start <= observedAt, observedAt < current.end,
              current.start <= trustedDate, trustedDate < current.end else {
            throw CanonicalSyncError.invalidIntent
        }
    }
}
