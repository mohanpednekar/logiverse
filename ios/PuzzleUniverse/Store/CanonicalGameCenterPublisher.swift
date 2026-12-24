import Foundation
import GameKit
import PuzzleCore

/// A mirror, never the account authority. No auth handler is installed here.
/// The approved private test configuration is compiled only into the signed-internal phone target.
/// No rank migration or reward is inferred from a current score or synthetic rivals.
@MainActor
final class CanonicalGameCenterPublisher {
    enum Outcome {
        case currentVerified
        case closedVerified(CanonicalLeagueClosedEvidence)
        case expiredNoContest(CanonicalLeagueExpiredEvidence)
    }

    let map: CanonicalLeagueBoardMap
    init(map: CanonicalLeagueBoardMap) { self.map = map }

    static func configured() -> CanonicalGameCenterPublisher? {
        #if LOGIVERSE_DEV_MODE && LOGIVERSE_CANONICAL_INTERNAL
        guard CanonicalCloudRollout.isEnabled, DevMode.isCompiledIn,
              Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
              Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalContainer") as? String
                == CanonicalCloudRollout.internalContainerIdentifier else { return nil }

        // Verified in the approved internal App Store Connect setup. All 18 boards
        // are hidden/unsubmitted, recurring Monday 00:00 UTC, 7d duration + 7d
        // recurrence, ascending seconds and Best Score. GameKit cannot read the
        // direction/keep-best setting; this is the exact source attestation.
        // Keys use saved raw values, not ladder positions (v2 reorders 5/6/9/10).
        let boards: [String: String] = [
            "1:1": "logiverse.internal.league.v1.asteroid",
            "1:2": "logiverse.internal.league.v1.comet",
            "1:3": "logiverse.internal.league.v1.moon",
            "1:4": "logiverse.internal.league.v1.planet",
            "1:5": "logiverse.internal.league.v1.magnetar",
            "1:6": "logiverse.internal.league.v1.pulsar",
            "1:7": "logiverse.internal.league.v1.quasar",
            "1:8": "logiverse.internal.league.v1.singularity",
            "2:1": "logiverse.internal.league.v2.asteroid",
            "2:2": "logiverse.internal.league.v2.comet",
            "2:3": "logiverse.internal.league.v2.moon",
            "2:4": "logiverse.internal.league.v2.planet",
            "2:5": "logiverse.internal.league.v2.magnetar",
            "2:6": "logiverse.internal.league.v2.pulsar",
            "2:7": "logiverse.internal.league.v2.quasar",
            "2:8": "logiverse.internal.league.v2.singularity",
            "2:9": "logiverse.internal.league.v2.protostar",
            "2:10": "logiverse.internal.league.v2.hypergiant",
        ]
        let expected = Set([LeagueRulesVersion.classic, .expanded].flatMap { version in
            version.order.map { CanonicalLeagueBoardMap.key(version: version, league: $0) }
        })
        guard boards.count == 18, Set(boards.keys) == expected,
              Set(boards.values).count == 18,
              !boards.values.contains(LeagueGameCenter.weeklyLeaderboardID),
              let map = CanonicalLeagueBoardMap(boards: boards) else { return nil }
        return CanonicalGameCenterPublisher(map: map)
        #else
        return nil
        #endif
    }

    func publish(score: CanonicalLeagueScore, scope: CanonicalScope, calendar: CanonicalCalendar,
                 validateConfirmed: @MainActor () async throws -> Date) async throws -> Outcome {
        guard let plan = CanonicalLeaguePublication(score: score, scope: scope, calendar: calendar, map: map) else {
            throw CanonicalSyncError.invalidIntent
        }
        let observedAt = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
        let boards = try await GKLeaderboard.loadLeaderboards(IDs: [plan.occurrence.boardID])
        try checkPlayer(scope)
        guard boards.count == 1, let current = boards.first,
              let observed = occurrence(current), observed.boardID == plan.occurrence.boardID else {
            throw CanonicalSyncError.invalidIntent
        }

        if observedAt >= plan.occurrence.end {
            // Apple accepts no writes to expired occurrences. The returned previous
            // occurrence may skip weeks without entries; compare its exact dates.
            guard observed.start >= plan.occurrence.end else {
                throw CanonicalSyncError.invalidIntent
            }
            // Only a genuinely previous occurrence; a current object at its
            // expiry boundary may not yet expose final ranks.
            let previous: GKLeaderboard? = try await current.loadPreviousOccurrence()
            try checkPlayer(scope)
            guard let board = previous, let closed = occurrence(board) else {
                throw CanonicalSyncError.invalidIntent
            }
            if closed != plan.occurrence {
                // A successful later occurrence is not enough until the explicit
                // retention grace ends. Re-read the provider occurrence to avoid
                // acting on an inconsistent response; nil/error never qualifies.
                guard observedAt >= plan.noContestEligibleAt,
                      closed.start >= plan.occurrence.end,
                      let repeated = try await current.loadPreviousOccurrence(),
                      occurrence(repeated) == closed else { throw CanonicalSyncError.invalidIntent }
                try checkPlayer(scope)
                let date = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
                return .expiredNoContest(try plan.expiredEvidence(current: observed, laterPrevious: closed, at: date))
            }
            guard let entry = try await localEntry(board, scope: scope),
                  plan.verifiesClosedStanding(entry, observed: closed, at: observedAt) else {
                throw CanonicalSyncError.invalidIntent
            }
            let neighbors = try await adjacentEntries(board, scope: scope, entry: entry)
            let date = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
            return .closedVerified(try plan.closedEvidence(entry, observed: closed, neighbors: neighbors, at: date))
        }

        guard plan.accepts(observed, at: observedAt) else { throw CanonicalSyncError.invalidIntent }
        let previous = try await localEntry(current, scope: scope)
        let beforeSubmit = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
        guard plan.accepts(observed, at: beforeSubmit) else { throw CanonicalSyncError.expiredIntent }
        switch plan.decision(for: previous) {
        case .confirmed:
            return .currentVerified
        case .refuse:
            throw CanonicalSyncError.invalidIntent
        case .submit:
            // Instance method binds the loaded active occurrence. Never use class
            // submit by generic ID, which targets whichever occurrence is current.
            try checkPlayer(scope)
            try await current.submitScore(score.seconds, context: plan.context, player: GKLocalPlayer.local)
        }
        // A successful SDK call alone isn't a verified result. On an ambiguous
        // response the next retry reads the same exact absolute entry first.
        try checkPlayer(scope)
        let saved = try await localEntry(current, scope: scope)
        let afterSubmit = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
        guard plan.accepts(observed, at: afterSubmit), let saved,
              plan.decision(for: saved) == .confirmed else { throw CanonicalSyncError.ambiguousCommit }
        return .currentVerified
    }

    private func validatedDate(scope: CanonicalScope,
                               validateConfirmed: @MainActor () async throws -> Date) async throws -> Date {
        try checkPlayer(scope)
        let date = try await validateConfirmed()
        try checkPlayer(scope)
        return date
    }

    private func checkPlayer(_ scope: CanonicalScope) throws {
        try Task.checkCancellation()
        guard CanonicalGameCenterIdentity.currentPlayerID() == scope.gamePlayer else { throw CanonicalSyncError.wrongAccount }
    }

    private func occurrence(_ board: GKLeaderboard) -> CanonicalLeagueOccurrence? {
        guard board.type == .recurring, let start = board.startDate, board.duration.isFinite, board.duration > 0 else { return nil }
        return .init(boardID: board.baseLeaderboardID, start: start, end: start.addingTimeInterval(board.duration))
    }

    /// Confirm the identical local row and population in a second read with the
    /// immediate neighbors. Missing/skipped/duplicated ranks and equal neighboring
    /// times cannot establish a unique placing. Do not persist other player IDs.
    private func adjacentEntries(_ board: GKLeaderboard, scope: CanonicalScope,
                                 entry: CanonicalLeagueProviderEntry) async throws -> [CanonicalLeagueNeighbor] {
        try checkPlayer(scope)
        let first = entry.rank > 1 ? entry.rank - 1 : entry.rank
        let last = entry.rank < entry.participants ? entry.rank + 1 : entry.rank
        let (local, rows, count) = try await board.loadEntries(for: .global, timeScope: .allTime,
            range: NSRange(location: first, length: last - first + 1))
        try checkPlayer(scope)
        guard let local, providerEntry(local, population: count) == entry,
              rows.count == last - first + 1, Set(rows.map(\.rank)) == Set(first...last),
              rows.filter({ $0.player.gamePlayerID == scope.gamePlayer }).count == 1,
              let own = rows.first(where: { $0.rank == entry.rank }),
              providerEntry(own, population: count) == entry else { throw CanonicalSyncError.ambiguousCommit }
        return rows.filter { $0.rank != entry.rank }.map {
            CanonicalLeagueNeighbor(rank: $0.rank, seconds: $0.score, context: $0.context, date: $0.date)
        }
    }

    private func providerEntry(_ entry: GKLeaderboard.Entry, population: Int) -> CanonicalLeagueProviderEntry {
        .init(player: entry.player.gamePlayerID, seconds: entry.score, context: entry.context,
              date: entry.date, rank: entry.rank, participants: population)
    }

    private func localEntry(_ board: GKLeaderboard, scope: CanonicalScope) async throws -> CanonicalLeagueProviderEntry? {
        try checkPlayer(scope)
        let (entry, _, count) = try await board.loadEntries(for: .global, timeScope: .allTime,
                                                            range: NSRange(location: 1, length: 1))
        try checkPlayer(scope)
        guard let entry else { return nil }
        guard entry.player.gamePlayerID == scope.gamePlayer else { throw CanonicalSyncError.wrongAccount }
        return providerEntry(entry, population: count)
    }
}
