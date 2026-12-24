import GameKit
import PuzzleCore
import SwiftUI

/// A race against a friend's time, turn by turn. The board waits behind Start, and the clock then
/// runs in real time until the solve, as a league try does.
struct TurnRaceScreen: View {
    enum Purpose {
        /// Play first, then send the time to beat.
        case challenge(GKPlayer)
        /// Answer a game a friend sent.
        case reply(TurnMatches.Item)
        /// Dev mode: nothing is sent.
        case practice
    }

    let puzzle: SharedPuzzle
    let purpose: Purpose
    @Environment(\.dismiss) private var dismiss
    @State private var session: GameSession?
    @State private var input = BoardInput()
    @State private var result: FriendMatch.Result?
    @State private var sending = false
    @State private var sent = false
    @State private var confirmGiveUp = false

    /// Where an unfinished answer waits, so leaving keeps the board and never stops the clock.
    private var saveKey: String? {
        if case .reply(let item) = purpose { return "friend-game.\(item.id)" }
        return nil
    }

    private struct Saved: Codable {
        var started: Date
        var session: GameSession
    }

    @State private var started: Date?

    var body: some View {
        NavigationStack {
            ZStack {
                StarfieldBackground(accent: puzzle.kind.color)
                if let result {
                    finished(result)
                } else if let session {
                    VStack(spacing: 12) {
                        header(session)
                        FriendBoard(session: session, input: $input, perform: perform)
                        Spacer(minLength: 0)
                    }
                } else {
                    startCard
                }
            }
            .navigationTitle(puzzle.kind.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if session != nil && result == nil {
                        Button("Give up") { confirmGiveUp = true }
                    }
                }
            }
            .confirmationDialog("Give up?", isPresented: $confirmGiveUp, titleVisibility: .visible) {
                Button("Give up", role: .destructive) { end(solved: false) }
                Button("Keep playing", role: .cancel) {}
            }
            .task { restore() }
            .task(id: started) {
                while !Task.isCancelled, started != nil, result == nil {
                    try? await Task.sleep(for: .seconds(1))
                    tick()
                }
            }
        }
    }

    private var startCard: some View {
        VStack(spacing: 14) {
            Text("\(puzzle.difficulty.displayName). Start begins a continuous timer, even if you leave.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            if case .reply(let item) = purpose, let theirs = item.match.creatorResult {
                Text(theirs.solved ? "Time to beat: \(TimeInterval(theirs.seconds).clockString)" : "They didn't finish it.")
                    .font(.headline.monospacedDigit())
            }
            Button {
                start()
            } label: {
                Label("Start", systemImage: "flag.checkered")
                    .font(.title3.bold())
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(puzzle.kind.color, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("friend-start")
        }
        .padding(24)
    }

    private func header(_ session: GameSession) -> some View {
        Text(session.effectiveElapsed.clockString)
            .font(.title3.monospacedDigit().weight(.semibold))
            .accessibilityLabel("Time, \(session.effectiveElapsed.clockString)")
    }

    private func finished(_ result: FriendMatch.Result) -> some View {
        VStack(spacing: 14) {
            Text(result.solved ? "Solved in \(TimeInterval(result.seconds).clockString)" : "Not solved")
                .font(.title2.bold().monospacedDigit())
            if case .practice = purpose {
                Text("Practice: nothing was sent.").font(.subheadline)
            } else if sent {
                Text("Sent.").font(.subheadline)
            } else if sending {
                ProgressView()
            } else {
                Button("Send") { send(result) }.buttonStyle(.borderedProminent)
            }
            Button("Done") { dismiss() }.buttonStyle(.bordered)
        }
        .padding(24)
    }

    private func start() {
        guard let board = puzzle.puzzle() else { return }
        session = GameSession(puzzle: board)
        started = .now
        keep()
        Haptics.shared.play(.countdownGo)
    }

    private func restore() {
        guard session == nil, result == nil, let saveKey,
              let data = UserDefaults.standard.data(forKey: saveKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        session = saved.session
        started = saved.started
        tick()
    }

    private func keep() {
        guard let saveKey, let started, let session,
              let data = try? JSONEncoder().encode(Saved(started: started, session: session)) else { return }
        UserDefaults.standard.set(data, forKey: saveKey)
    }

    private func tick() {
        guard let started, var s = session, !s.completed, result == nil else { return }
        s.elapsed = Date.now.timeIntervalSince(started)
        session = s
    }

    private func perform(_ action: CanonicalBoardAction) -> Bool {
        tick()
        guard result == nil, let session, let next = action.played(on: session) else { return false }
        self.session = next
        keep()
        if next.completed {
            end(solved: true)
            Haptics.shared.play(.solved)
        }
        return true
    }

    private func end(solved: Bool) {
        guard let session else { return }
        let outcome = FriendMatch.Result(seconds: Int(session.effectiveElapsed.rounded()), solved: solved)
        result = outcome
        if case .practice = purpose { return }
        send(outcome)
    }

    private func send(_ outcome: FriendMatch.Result) {
        guard !sending, !sent else { return }
        sending = true
        Task {
            let me = GKLocalPlayer.local.gamePlayerID
            switch purpose {
            case .challenge(let friend):
                sent = await TurnMatches.shared.send(.race(puzzle, from: me, result: outcome), to: friend)
            case .reply(let item):
                var match = item.match
                if (try? match.record(outcome, by: me)) != nil {
                    sent = await TurnMatches.shared.finish(item.game, with: match)
                }
            case .practice:
                break
            }
            sending = false
            if sent, let saveKey { UserDefaults.standard.removeObject(forKey: saveKey) }
        }
    }
}

/// A friend's board, with the hints you can send back: a direction and nothing else.
struct HelpAnswerScreen: View {
    let match: FriendMatch
    /// Nil in dev mode's preview.
    let item: TurnMatches.Item?
    @Environment(\.dismiss) private var dismiss
    @State private var choice: FriendHint?
    @State private var sending = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                StarfieldBackground(accent: match.puzzle.kind.color)
                if let puzzle = match.puzzle.puzzle(), let session = board(puzzle) {
                    VStack(spacing: 14) {
                        PuzzleBoard(session: session, conflicts: session.conflicts,
                                    hintCells: Set(choice?.cells(for: puzzle) ?? []))
                            .allowsHitTesting(false)
                            .frame(maxWidth: 640)
                        Picker("Where should they look?", selection: $choice) {
                            Text("Choose a place").tag(FriendHint?.none)
                            ForEach(FriendHint.choices(for: puzzle), id: \.self) { hint in
                                Text(hint.text(for: puzzle)).tag(FriendHint?.some(hint))
                            }
                        }
                        if failed { Text("Couldn't send. Try again.").font(.caption) }
                        Button("Send hint") { send() }
                            .buttonStyle(.borderedProminent)
                            .disabled(choice == nil || sending)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                } else {
                    Text("This version of Logiverse can't open that puzzle.").padding()
                }
            }
            .navigationTitle("Give a hint")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    /// The asker's board as they left it, built by replaying their entries on the puzzle.
    private func board(_ puzzle: Puzzle) -> GameSession? {
        var session = GameSession(puzzle: puzzle)
        guard let entries = match.board, entries.count == puzzle.cellCount else { return nil }
        for (cell, value) in entries.enumerated() where !session.isGiven(cell) && value != session.entries[cell] {
            if puzzle.kind.isMoveBased { break }
            session.set(cell, to: value.flatMap { puzzle.symbols.contains($0) ? $0 : nil })
        }
        return session
    }

    private func send() {
        guard let choice else { return }
        guard let item else {
            dismiss()
            return
        }
        sending = true
        failed = false
        Task {
            var answered = match
            if (try? answered.answer(choice, by: GKLocalPlayer.local.gamePlayerID)) != nil,
               await TurnMatches.shared.finish(item.game, with: answered) {
                Haptics.shared.play(.confirm)
                dismiss()
            } else {
                failed = true
            }
            sending = false
        }
    }
}

/// The live race: the countdown, your board and how far the other player is.
struct LiveRaceScreen: View {
    @State var controller: LiveRaceController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                StarfieldBackground(accent: controller.race.puzzle?.kind.color ?? .purple)
                VStack(spacing: 12) {
                    status
                    if let left = controller.countdown {
                        Spacer()
                        Text("\(left)")
                            .font(.system(size: 96, weight: .heavy, design: .rounded).monospacedDigit())
                            .accessibilityLabel("Starting in \(left)")
                        Spacer()
                    } else if let session = controller.session {
                        FriendBoard(session: session, input: Binding(get: { controller.input }, set: { controller.input = $0 }),
                                    locked: controller.isLocked, perform: controller.perform)
                        Spacer(minLength: 0)
                    } else {
                        Spacer()
                        ProgressView("Waiting for \(controller.opponentName)…")
                        Spacer()
                    }
                }
            }
            .navigationTitle(controller.race.puzzle?.kind.displayName ?? "Live race")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Leave") { dismiss() } } }
            .task { controller.begin() }
            .onDisappear { controller.leave() }
        }
        .interactiveDismissDisabled()
    }

    private var status: some View {
        VStack(spacing: 4) {
            if let outcome = controller.race.outcome {
                Text(outcome == .won ? "You won" : outcome == .lost ? "\(controller.opponentName) won" : "A tie")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
            } else if controller.race.isIncompatible {
                Text("\(controller.opponentName) needs to update Logiverse.").font(.headline)
            } else if let theirs = controller.race.theirSeconds {
                Text("\(controller.opponentName) finished in \(TimeInterval(theirs).clockString)")
                    .font(.headline.monospacedDigit())
            } else if controller.session != nil {
                ProgressView(value: controller.race.opponentProgress) {
                    Text(controller.opponentName).font(.caption)
                }
                .padding(.horizontal, 24)
            }
            if let session = controller.session {
                Text(TimeInterval(controller.race.mySeconds.map(Double.init) ?? session.effectiveElapsed).clockString)
                    .font(.title3.monospacedDigit().weight(.semibold))
            }
        }
    }
}
