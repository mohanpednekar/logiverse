import Foundation

/// A V4-specific provider contract. No legacy time board can be supplied here.
/// The native verifier must attest a complete, exact closed occurrence from
/// Game Center. Creating a value locally does not authenticate provider data.
public struct WeeklyLeagueStanding: Sendable {
    public struct Entry: Sendable {
        public let player: String
        public let points: Int64
        public let context: Int
        public let submittedAt: Date
        public init(player: String, points: Int64, context: Int, submittedAt: Date) {
            self.player = player; self.points = points; self.context = context; self.submittedAt = submittedAt
        }
    }
    public let scope: CanonicalScope
    public let boardID: String
    public let week: LeagueWeek
    public let league: League
    public let start: Date
    public let end: Date
    public let observedAt: Date
    public let population: Int
    public let entries: [Entry]

    public init(scope: CanonicalScope, boardID: String, week: LeagueWeek, league: League, start: Date, end: Date,
                observedAt: Date, population: Int, entries: [Entry]) {
        self.scope = scope; self.boardID = boardID; self.week = week; self.league = league
        self.start = start; self.end = end; self.observedAt = observedAt; self.population = population; self.entries = entries
    }
    public static func context(week: LeagueWeek, league: League) -> Int {
        week.monday.dayNumber * 256 + WeeklyLeaguePolicy.version * 16 + league.rawValue
    }

    /// Requires the verified full cohort, not merely a rank or fabricated
    /// population. Equal totals share rank by counting strictly greater totals.
    public func rank(for ledger: WeeklyLeagueLedger, scope expected: CanonicalScope,
                     boardID expectedBoard: String, trustedDate: Date) -> Int? {
        guard scope == expected, scope.isValid, scope.environment == .internalTest, !boardID.isEmpty, boardID == expectedBoard,
              ledger.isRanked, ledger.isValid, ledger.played, ledger.week == week, ledger.league == league,
              LeagueScoring.playerKey(for: scope.gamePlayer) == ledger.playerKey,
              start == CanonicalCalendar.globalLeague.boundary(of: week.monday),
              end == CanonicalCalendar.globalLeague.boundary(of: week.next.monday),
              trustedDate >= observedAt, trustedDate.timeIntervalSince(observedAt) <= 120, observedAt >= end,
              population > 0, entries.count == population, Set(entries.map(\.player)).count == population else { return nil }
        let context = Self.context(week: week, league: league)
        guard entries.allSatisfy({ !$0.player.isEmpty && $0.points >= 0 && $0.context == context && $0.submittedAt >= start && $0.submittedAt < end }),
              let player = entries.first(where: { $0.player == scope.gamePlayer }), player.points == ledger.total else { return nil }
        return 1 + entries.filter { $0.points > player.points }.count
    }
}

public enum WeeklyLeagueHonor: String, Codable, Hashable, Sendable {
    case crown, halo, orbit

    public var photons: Int { self == .crown ? 100 : self == .halo ? 50 : 20 }
    public static func highest(rank: Int) -> Self? {
        switch rank {
        case 1: .crown
        case 2...3: .halo
        case 4...10: .orbit
        default: nil
        }
    }
}

public struct WeeklyLeagueHonors: Codable, Hashable, Sendable {
    public struct Trophy: Codable, Hashable, Sendable {
        public let occurrence: LeagueWeek
        public let playerKey: UInt64
        public let honor: WeeklyLeagueHonor
    }
    public private(set) var trophies: [Trophy] = []
    public var crowns: Int { trophies.filter { $0.honor == .crown }.count }
    public var halos: Int { trophies.filter { $0.honor == .crown || $0.honor == .halo }.count }
    public var orbits: Int { trophies.count }
    public var championThemeUnlocked: Bool { crowns > 0 }

    /// Derived only from the dated verified receipts; there is no purchase,
    /// random drop, Dev grant or competitive power associated with these.
    public static let championSkyID = "honor.v1.league.champion-sky"
    public var collectibles: [JourneyHonor] {
        var result = trophies.map { trophy in
            let name: String = switch trophy.honor {
            case .crown: "Crown"
            case .halo: "Halo"
            case .orbit: "Orbit"
            }
            return JourneyHonor(id: "honor.v1.league.trophy.\(trophy.playerKey).\(trophy.occurrence.monday.description)",
                kind: .cosmosTrophy, name: name, origin: "Singularity · \(trophy.occurrence.description)")
        }
        for (count, honor) in [(crowns, WeeklyLeagueHonor.crown), (halos, .halo), (orbits, .orbit)] where count > 0 {
            let names: [WeeklyLeagueHonor: String] = [.crown: "Champion", .halo: "Podium", .orbit: "Top10"]
            result.append(.init(id: "honor.v1.league.badge.\(honor.rawValue)", kind: .badge,
                                name: names[honor] ?? honor.rawValue, origin: "First Singularity \(honor.rawValue)"))
        }
        if championThemeUnlocked {
            result.append(.init(id: Self.championSkyID, kind: .animatedTheme,
                                name: "Crowned Singularity", origin: "First verified Singularity Championship"))
        }
        return result
    }

    /// Called only inside the same acknowledged transaction as a verified
    /// occurrence settlement. Highest trophy only; cumulative achievement counts.
    mutating func award(week: LeagueWeek, playerKey: UInt64, rank: Int) -> Int? {
        guard playerKey != 0, !trophies.contains(where: { $0.occurrence == week && $0.playerKey == playerKey }) else { return nil }
        guard let honor = WeeklyLeagueHonor.highest(rank: rank) else { return 0 }
        trophies.append(.init(occurrence: week, playerKey: playerKey, honor: honor))
        return honor.photons
    }
}

/// One value transaction: never mutate either the caller's ledger or Vault
/// until proof succeeds. The native canonical writer must CAS the pair as
/// one snapshot, not call this on a stale local branch.
public struct WeeklyLeagueSettlement: Sendable {
    public let state: LeagueState
    public let wallet: TokenBank
    public let results: [LeagueResult]

    public static func applying(evidence: WeeklyLeagueStanding, to state: LeagueState, wallet: TokenBank,
                                scope: CanonicalScope, configuredBoardID: String,
                                trustedDate: Date) throws -> Self {
        var next = state
        let results = try next.settleVerifiedWeekly(evidence, scope: scope,
                                                     configuredBoardID: configuredBoardID, trustedDate: trustedDate)
        var vault = wallet
        // Past unverified rankings must not retroactively regenerate Core.
        // Capacity moves prospectively when proof is accepted. Each award is
        // one ledger settlement and one credit in the same proposed snapshot.
        for result in results {
            vault = vault.addingLeagueReward(result.photonReward ?? 0, at: trustedDate)
        }
        vault = vault.changingLeagueBonus(to: next.leagueBonus, at: trustedDate)
        return .init(state: next, wallet: vault, results: results)
    }
}
