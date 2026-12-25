import GameKit
import PuzzleCore
import SwiftUI

/// Runs one live race over a Game Center match: the shared countdown, this player's board and
/// what the other one reports.
@MainActor
@Observable
final class LiveRaceController: NSObject, GKMatchDelegate {
    private(set) var race: LiveRace
    private(set) var session: GameSession?
    private(set) var countdown: Int?
    var input = BoardInput()
    private(set) var opponentName = "Your opponent"
    @ObservationIgnored private let match: GKMatch
    @ObservationIgnored private let offer: SharedPuzzle
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var hello: Task<Void, Never>?
    @ObservationIgnored private var started: Date?

    init(match: GKMatch, offer: SharedPuzzle) {
        self.match = match
        self.offer = offer
        race = LiveRace(me: GKLocalPlayer.local.gamePlayerID, opponent: "", offer: offer)
        super.init()
        match.delegate = self
        if match.expectedPlayerCount == 0, let peer = match.players.first {
            adopt(id: peer.gamePlayerID, name: peer.displayName)
        }
    }

    /// The other player can connect after the match is handed over; who picks the puzzle
    /// depends on knowing them.
    private func adopt(id: String, name: String) {
        guard race.opponent.isEmpty, race.phase == .waiting else { return }
        opponentName = name
        race = LiveRace(me: GKLocalPlayer.local.gamePlayerID, opponent: id, offer: offer)
    }

    var isLocked: Bool { countdown != nil || race.mySeconds != nil || race.phase != .playing }

    /// Says hello until the other side has answered with the start.
    func begin() {
        hello?.cancel()
        hello = Task { [weak self] in
            for _ in 0..<30 {
                guard let self, !Task.isCancelled, self.race.phase == .waiting else { return }
                if !self.race.opponent.isEmpty { self.send(self.race.opening) }
                try? await Task.sleep(for: .seconds(1))
            }
            // Nobody answered.
            guard !Task.isCancelled, let self, self.race.phase == .waiting else { return }
            self.dropped()
        }
    }

    /// Leaving a race that is still on gives it up.
    func leave() {
        task?.cancel()
        hello?.cancel()
        if race.mySeconds == nil { send(race.forfeit()) }
        match.delegate = nil
        // A moment for the last message to leave.
        let match = match
        Task {
            try? await Task.sleep(for: .seconds(1))
            match.disconnect()
        }
    }

    func perform(_ action: CanonicalBoardAction) -> Bool {
        guard !isLocked, var session else { return false }
        // The real time, even before the next tick after coming back to the app.
        if let started { session.elapsed = Date.now.timeIntervalSince(started) }
        guard let next = action.played(on: session) else { return false }
        self.session = next
        if next.completed {
            task?.cancel()
            send(race.finish(seconds: Int(next.effectiveElapsed.rounded())))
            Haptics.shared.play(.solved)
            stopIfOver()
        } else {
            send([.progress(Self.filled(next))])
        }
        return true
    }

    /// How much of the board is filled. Not how much is right, which would work as a free Check.
    private static func filled(_ s: GameSession) -> Double {
        let open = (0..<s.puzzle.cellCount).filter { !s.isGiven($0) }
        guard !open.isEmpty, !s.puzzle.kind.isMoveBased else { return 0 }
        return Double(open.filter { s.entries[$0] != nil }.count) / Double(open.count)
    }

    private func send(_ messages: [LiveRace.Message]) {
        for message in messages {
            guard let data = try? JSONEncoder().encode(message) else { continue }
            try? match.sendData(toAllPlayers: data, with: .reliable)
        }
    }

    private func received(_ data: Data) {
        guard data.count < 4096, let message = try? JSONDecoder().decode(LiveRace.Message.self, from: data) else { return }
        send(race.receive(message))
        stopIfOver()
        startIfReady()
    }

    private func dropped() {
        race.disconnected()
        stopIfOver()
    }

    /// A decided race stops its countdown, clock and ticks.
    private func stopIfOver() {
        guard race.phase == .over else { return }
        hello?.cancel()
        task?.cancel()
        countdown = nil
    }

    private func startIfReady() {
        guard task == nil, race.phase == .playing, let shared = race.puzzle else { return }
        hello?.cancel()
        countdown = ClockStart.multiplayer.countdownSeconds
        task = Task { [weak self] in
            // Built while the countdown runs, so both boards open together.
            let board = Task.detached(priority: .userInitiated) { shared.puzzle() }
            var left = ClockStart.multiplayer.countdownSeconds
            while left > 0 {
                guard let self, !Task.isCancelled else { return }
                self.countdown = left
                Haptics.shared.play(.countdownTick)
                try? await Task.sleep(for: .seconds(1))
                left -= 1
            }
            let puzzle = await board.value
            guard let self, !Task.isCancelled, let puzzle else { return }
            self.session = GameSession(puzzle: puzzle)
            self.countdown = nil
            self.started = .now
            Haptics.shared.play(.countdownGo)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let started = self.started, var s = self.session, !s.completed else { return }
                // The real time since the start, so leaving the app never helps.
                s.elapsed = Date.now.timeIntervalSince(started)
                self.session = s
                Haptics.shared.play(.clockTick)
            }
        }
    }

    // MARK: GKMatchDelegate

    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        let id = player.gamePlayerID, name = player.displayName
        Task { @MainActor [weak self] in
            self?.adopt(id: id, name: name)
            self?.received(data)
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        let id = player.gamePlayerID, name = player.displayName
        Task { @MainActor [weak self] in
            switch state {
            case .connected: self?.adopt(id: id, name: name)
            case .disconnected: self?.dropped()
            default: break
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: (any Error)?) {
        Task { @MainActor [weak self] in self?.dropped() }
    }
}

/// Apple's screen for inviting a friend or finding a player for a live race.
struct MatchmakerView: UIViewControllerRepresentable {
    var invite: GKInvite?
    let onMatch: (GKMatch) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        let controller = invite.flatMap { GKMatchmakerViewController(invite: $0) }
            ?? GKMatchmakerViewController(matchRequest: request)
        // Nil only when Game Center can't take matches right now.
        guard let controller else { return UIViewController() }
        controller.matchmakerDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onMatch: onMatch, onCancel: onCancel) }

    final class Coordinator: NSObject, GKMatchmakerViewControllerDelegate {
        private let onMatch: (GKMatch) -> Void
        private let onCancel: () -> Void

        init(onMatch: @escaping (GKMatch) -> Void, onCancel: @escaping () -> Void) {
            self.onMatch = onMatch
            self.onCancel = onCancel
        }

        func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) { onCancel() }
        func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: any Error) { onCancel() }
        func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) { onMatch(match) }
    }
}
