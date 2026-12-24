import GameKit
import PuzzleCore

/// Turn-by-turn games with friends (Game Center): sent puzzles, duels and hint requests.
@MainActor
@Observable
final class TurnMatches {
    static let shared = TurnMatches()

    struct Item: Identifiable {
        let game: GKTurnBasedMatch
        let match: FriendMatch
        var id: String { game.matchID }

        @MainActor var sentByMe: Bool { match.creator == GKLocalPlayer.local.gamePlayerID }
        @MainActor var needsMe: Bool {
            game.status != .ended && game.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
        }
        @MainActor var opponentName: String {
            game.participants.compactMap(\.player)
                .first { $0.gamePlayerID != GKLocalPlayer.local.gamePlayerID }?.displayName ?? "A player"
        }
    }

    private(set) var items: [Item] = []
    private(set) var failed = false

    private init() {}

    func refresh() async {
        guard GKLocalPlayer.local.isAuthenticated else {
            items = []
            return
        }
        do {
            let games = try await GKTurnBasedMatch.loadMatches()
            var loaded: [(Date, Item)] = []
            for game in games {
                let data: Data? = try? await game.loadMatchData()
                // Matches this version can't read are left alone.
                guard let data, let match = try? FriendMatch.decode(data) else { continue }
                let last = game.participants.compactMap(\.lastTurnDate).max() ?? .distantPast
                loaded.append((last, Item(game: game, match: match)))
            }
            items = loaded.sorted { $0.0 > $1.0 }.map(\.1)
            failed = false
        } catch {
            failed = true
        }
    }

    /// Starts a game with a friend and hands them the first turn.
    func send(_ match: FriendMatch, to friend: GKPlayer) async -> Bool {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.recipients = [friend]
        request.inviteMessage = match.mode == .help ? "Can you give me a hint?" : "Try this puzzle."
        do {
            let data = try match.encoded()
            let game = try await GKTurnBasedMatch.find(for: request)
            let others = game.participants.filter { $0.player?.gamePlayerID != GKLocalPlayer.local.gamePlayerID }
            try await game.endTurn(withNextParticipants: others, turnTimeout: GKTurnTimeoutDefault, match: data)
            await refresh()
            return true
        } catch {
            return false
        }
    }

    /// Answers a game, which ends it.
    func finish(_ game: GKTurnBasedMatch, with match: FriendMatch) async -> Bool {
        for participant in game.participants {
            if let winner = match.winner {
                participant.matchOutcome = participant.player?.gamePlayerID == winner ? .won : .lost
            } else {
                participant.matchOutcome = .tied
            }
        }
        do {
            try await game.endMatchInTurn(withMatch: try match.encoded())
            await refresh()
            return true
        } catch {
            return false
        }
    }

    /// Takes a finished game off the list.
    func remove(_ item: Item) async {
        guard item.game.status == .ended else { return }
        try? await item.game.remove()
        await refresh()
    }
}
