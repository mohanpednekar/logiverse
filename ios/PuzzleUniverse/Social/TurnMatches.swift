import GameKit
import Observation
import PuzzleCore

/// Turn-by-turn games with friends (Game Center): sent puzzles, duels and hint requests.
@MainActor
@Observable
final class TurnMatches {
    static let shared = TurnMatches()

    struct Item: Identifiable {
        let game: GKTurnBasedMatch
        let match: FriendMatch
        /// The hint in words, worked out once: it takes building the puzzle.
        let hintText: String?
        var id: String { game.matchID }

        @MainActor var sentByMe: Bool { match.creator == GKLocalPlayer.local.gamePlayerID }
        /// The sender took it back: Game Center forfeits only their side.
        var withdrawn: Bool {
            !match.isFinished && game.participants.contains {
                $0.player?.gamePlayerID == match.creator && $0.matchOutcome == GKTurnBasedMatch.Outcome.quit
            }
        }
        @MainActor var needsMe: Bool {
            !withdrawn && game.status != .ended && game.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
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
                guard let data else { continue }
                // Checking a match builds its puzzle, so it happens off the main actor.
                let checked = await Task.detached(priority: .userInitiated) { () -> (FriendMatch, String?)? in
                    guard let match = try? FriendMatch.decode(data) else { return nil }
                    let text = match.hint.flatMap { hint in match.puzzle.puzzle().map { hint.text(for: $0) } }
                    return (match, text)
                }.value
                guard let (match, hintText) = checked else { continue }
                let last = game.participants.compactMap(\.lastTurnDate).max() ?? .distantPast
                loaded.append((last, Item(game: game, match: match, hintText: hintText)))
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
        var created: GKTurnBasedMatch?
        do {
            let data = try match.encoded()
            let game = try await GKTurnBasedMatch.find(for: request)
            created = game
            let others = game.participants.filter { $0.player?.gamePlayerID != GKLocalPlayer.local.gamePlayerID }
            try await game.endTurn(withNextParticipants: others, turnTimeout: GKTurnTimeoutDefault, match: data)
            await refresh()
            return true
        } catch {
            // An empty game would never be listed, so it couldn't be removed later.
            if let created { await quit(created, data: Data()) }
            return false
        }
    }

    /// Answers a game, which ends it.
    func finish(_ game: GKTurnBasedMatch, with match: FriendMatch) async -> Bool {
        var game = game
        // A game made in code still counts its recipient as invited until it's accepted.
        if game.participants.contains(where: {
            $0.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID && $0.status == .invited
        }), let accepted = try? await game.acceptInvite() {
            game = accepted
        }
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

    /// Takes a game off the list, withdrawing or declining one that is still open.
    func discard(_ item: Item) async {
        await quit(item.game, data: (try? item.match.encoded()) ?? Data())
        await refresh()
    }

    private func quit(_ game: GKTurnBasedMatch, data: Data) async {
        let invited = game.participants.contains {
            $0.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID && $0.status == .invited
        }
        if invited {
            try? await game.declineInvite()
        } else if game.status != .ended {
            if game.currentParticipant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID {
                // Only my side quit, so a friend declining never reads as the sender withdrawing.
                for participant in game.participants where participant.matchOutcome == GKTurnBasedMatch.Outcome.none {
                    participant.matchOutcome = participant.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
                        ? .quit : .tied
                }
                try? await game.endMatchInTurn(withMatch: data)
            } else {
                try? await game.participantQuitOutOfTurn(with: .quit)
            }
        }
        try? await game.remove()
    }
}
