import Foundation
import GameKit
import PuzzleCore

/// A mirror, never the account authority. No auth handler is installed here.
/// Configuration is intentionally absent until the owner approves signed Apple setup.
/// No rank migration or reward is inferred from a current score or synthetic rivals.
@MainActor
final class CanonicalGameCenterPublisher {
    enum Outcome {
        case currentVerified
        case closedVerified(CanonicalLeagueProviderEntry)
    }

    private let map: CanonicalLeagueBoardMap
    init(map: CanonicalLeagueBoardMap) { self.map = map }

    static func configured() -> CanonicalGameCenterPublisher? {
        guard CanonicalCloudRollout.isEnabled, DevMode.isCompiledIn,
              Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt",
              // Deliberate signed-config attestation: GameKit does not expose the ASC
              // score direction/keep-best settings through this read API.
              Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalLeagueAscendingBestVerified") as? Bool == true,
              let boards = Bundle.main.object(forInfoDictionaryKey: "LogiverseCanonicalLeagueLeaderboards") as? [String: String],
              !boards.values.contains(LeagueGameCenter.weeklyLeaderboardID),
              let map = CanonicalLeagueBoardMap(boards: boards) else { return nil }
        return CanonicalGameCenterPublisher(map: map)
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
            let board: GKLeaderboard
            if observed == plan.occurrence { board = current }
            else {
                let previous: GKLeaderboard? = try await current.loadPreviousOccurrence()
                guard let previous else { throw CanonicalSyncError.invalidIntent }
                board = previous
            }
            try checkPlayer(scope)
            guard let closed = occurrence(board), closed == plan.occurrence else {
                throw CanonicalSyncError.invalidIntent
            }
            let entry = try await localEntry(board, scope: scope)
            let date = try await validatedDate(scope: scope, validateConfirmed: validateConfirmed)
            guard let entry, plan.verifiesClosedStanding(entry, observed: closed, at: date) else {
                throw CanonicalSyncError.invalidIntent
            }
            return .closedVerified(entry)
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

    private func localEntry(_ board: GKLeaderboard, scope: CanonicalScope) async throws -> CanonicalLeagueProviderEntry? {
        try checkPlayer(scope)
        let (entry, _, count) = try await board.loadEntries(for: .global, timeScope: .allTime,
                                                            range: NSRange(location: 1, length: 1))
        try checkPlayer(scope)
        guard let entry else { return nil }
        guard entry.player.gamePlayerID == scope.gamePlayer else { throw CanonicalSyncError.wrongAccount }
        return .init(player: entry.player.gamePlayerID, seconds: entry.score, context: entry.context,
                     date: entry.date, rank: entry.rank, participants: count)
    }
}
