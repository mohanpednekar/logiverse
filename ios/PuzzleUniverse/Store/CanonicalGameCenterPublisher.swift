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

/// Dedicated V4 higher-score mirror. Never instantiate from the V1/V2 map.
/// The factory deliberately remains absent until App Store Connect's real
/// descending, best-score, weekly UTC boards are approved and attested.
@MainActor
final class CanonicalWeeklyLeaguePublisher {
    enum Outcome {
        case currentVerified
        case closedVerified(WeeklyLeagueStanding)
        case expiredNoContest(WeeklyLeagueExpiredStanding)
    }
    let map: WeeklyLeagueBoardMap
    init(map: WeeklyLeagueBoardMap) { self.map = map }

    func publish(score: WeeklyLeagueScoreStatement, scope: CanonicalScope,
                 validateConfirmed: @MainActor () async throws -> Date) async throws -> Outcome {
        guard scope.isValid, scope.environment == .internalTest,
              score.version == WeeklyLeaguePolicy.version,
              score.playerKey == LeagueScoring.playerKey(for: scope.gamePlayer),
              let points = Int(exactly: score.points), points >= 0,
              let boardID = map.board(for: score.league) else { throw CanonicalSyncError.invalidIntent }
        let calendar = CanonicalCalendar.globalLeague
        let start = calendar.boundary(of: score.week.monday)
        let end = calendar.boundary(of: score.week.next.monday)
        let expected = CanonicalLeagueOccurrence(boardID: boardID, start: start, end: end)
        let context = WeeklyLeagueStanding.context(week: score.week, league: score.league)
        let observedAt = try await validatedDate(scope, validateConfirmed)
        let boards = try await GKLeaderboard.loadLeaderboards(IDs: [boardID])
        try checkPlayer(scope)
        guard boards.count == 1, let current = boards.first, let currentOccurrence = occurrence(current),
              currentOccurrence.boardID == boardID else { throw CanonicalSyncError.invalidIntent }

        func valid(_ entry: GKLeaderboard.Entry) -> Bool {
            entry.player.gamePlayerID == scope.gamePlayer && entry.context == context &&
                entry.date >= start && entry.date < end && entry.score >= 0
        }
        if observedAt >= end {
            guard currentOccurrence.start >= end,
                  let closed = try await current.loadPreviousOccurrence(),
                  let closedOccurrence = occurrence(closed) else { throw CanonicalSyncError.invalidIntent }
            try checkPlayer(scope)
            if closedOccurrence != expected {
                guard observedAt >= end.addingTimeInterval(31 * 86_400),
                      closedOccurrence.start >= end, let repeated = try await current.loadPreviousOccurrence(),
                      occurrence(repeated) == closedOccurrence else { throw CanonicalSyncError.invalidIntent }
                let date = try await validatedDate(scope, validateConfirmed)
                let proof = WeeklyLeagueExpiredStanding(scope: scope, score: score, current: currentOccurrence,
                    laterPrevious: closedOccurrence, observedAt: date)
                guard proof.validates(scope: scope, score: score, boardID: boardID, trustedDate: date) else {
                    throw CanonicalSyncError.invalidIntent
                }
                return .expiredNoContest(proof)
            }
            let (local, firstRows, population) = try await closed.loadEntries(for: .global, timeScope: .allTime,
                range: NSRange(location: 1, length: 100))
            try checkPlayer(scope)
            guard let local, valid(local), local.score == points, population > 0, population <= 10_000,
                  local.rank >= 1, local.rank <= population, firstRows.count == min(100, population) else {
                throw CanonicalSyncError.invalidIntent
            }
            // Apple documents a max 100-rank range per request, not a fixed
            // 100-player league. Read the real complete cohort in pages. A
            // bounded internal request refuses incomplete or unstable proof.
            var rows = firstRows
            while rows.count < population {
                _ = try await validatedDate(scope, validateConfirmed)
                let size = min(100, population - rows.count)
                let (same, page, count) = try await closed.loadEntries(for: .global, timeScope: .allTime,
                    range: NSRange(location: rows.count + 1, length: size))
                try checkPlayer(scope)
                guard let same, valid(same), same.score == local.score, same.date == local.date,
                      same.rank == local.rank, count == population, page.count == size else { throw CanonicalSyncError.ambiguousCommit }
                rows.append(contentsOf: page)
            }
            guard rows.count == population, Set(rows.map(\.rank)) == Set(1...population),
                  Set(rows.map { $0.player.gamePlayerID }).count == population,
                  rows.allSatisfy({ $0.context == context && $0.date >= start && $0.date < end && $0.score >= 0 }),
                  let own = rows.first(where: { $0.player.gamePlayerID == scope.gamePlayer }),
                  valid(own), own.score == local.score, own.date == local.date, own.rank == local.rank else {
                throw CanonicalSyncError.ambiguousCommit
            }
            // Recheck the same player's actual closed occurrence and population
            // after paging, not an inferred rank or stale board.
            let (again, _, count) = try await closed.loadEntries(for: .global, timeScope: .allTime,
                                                                  range: NSRange(location: 1, length: 1))
            try checkPlayer(scope)
            guard count == population, let again, valid(again), again.rank == local.rank,
                  again.score == points, again.date == local.date, occurrence(closed) == expected else { throw CanonicalSyncError.ambiguousCommit }
            let date = try await validatedDate(scope, validateConfirmed)
            return .closedVerified(.init(scope: scope, boardID: boardID, week: score.week, league: score.league,
                start: start, end: end, observedAt: date, population: population,
                entries: rows.map { .init(player: $0.player.gamePlayerID, points: Int64($0.score), context: $0.context, submittedAt: $0.date) }))
        }

        guard currentOccurrence == expected, observedAt >= start else { throw CanonicalSyncError.invalidIntent }
        let (previous, _, _) = try await current.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
        let before = try await validatedDate(scope, validateConfirmed)
        guard before >= start, before < end else { throw CanonicalSyncError.expiredIntent }
        if let previous {
            guard valid(previous), previous.score <= points else { throw CanonicalSyncError.invalidIntent }
            if previous.score == points { return .currentVerified }
        }
        // Submit to this exact loaded occurrence, never a generic leaderboard ID.
        try await current.submitScore(points, context: context, player: GKLocalPlayer.local)
        let (saved, _, _) = try await current.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
        let after = try await validatedDate(scope, validateConfirmed)
        guard after >= start, after < end, let saved, valid(saved), saved.score == points else { throw CanonicalSyncError.ambiguousCommit }
        return .currentVerified
    }

    private func occurrence(_ board: GKLeaderboard) -> CanonicalLeagueOccurrence? {
        guard board.type == .recurring, let start = board.startDate, board.duration.isFinite, board.duration > 0 else { return nil }
        return .init(boardID: board.baseLeaderboardID, start: start, end: start.addingTimeInterval(board.duration))
    }
    private func checkPlayer(_ scope: CanonicalScope) throws {
        try Task.checkCancellation()
        guard CanonicalGameCenterIdentity.currentPlayerID() == scope.gamePlayer else { throw CanonicalSyncError.wrongAccount }
    }
    private func validatedDate(_ scope: CanonicalScope, _ validate: @MainActor () async throws -> Date) async throws -> Date {
        try checkPlayer(scope)
        let date = try await validate()
        try checkPlayer(scope)
        return date
    }
}
