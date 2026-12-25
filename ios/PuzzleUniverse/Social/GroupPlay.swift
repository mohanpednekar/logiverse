import Combine
import GroupActivities
import Observation
import PuzzleCore
import SwiftUI
import UIKit

/// The SharePlay activity: one board that everyone in the call or chat fills together.
struct GroupSolveActivity: GroupActivity {
    static let activityIdentifier = "com.mohanpednekar.logiverse.group-solve"
    let puzzle: SharedPuzzle
    /// Tells this player's own start apart from anyone else's of the same puzzle.
    let id: UUID

    var metadata: GroupActivityMetadata {
        var metadata = GroupActivityMetadata()
        metadata.title = "Solve \(puzzle.kind.displayName) together"
        metadata.type = .generic
        return metadata
    }
}

/// Runs a group solve: the SharePlay session, what travels over it and the screen it shows on.
/// Nothing here touches the player's save: a shared board earns no rewards or records.
@MainActor
@Observable
final class GroupPlay {
    static let shared = GroupPlay()

    private(set) var solve: GroupSolve?
    /// A friend's app is newer than this one.
    private(set) var needsUpdate = false
    private(set) var ended = false
    private(set) var isShowing = false
    var input = BoardInput()

    @ObservationIgnored private var session: GroupSession<GroupSolveActivity>?
    @ObservationIgnored private var messenger: GroupSessionMessenger?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var outbox: Task<Void, Never>?
    @ObservationIgnored private var listening: Task<Void, Never>?
    /// The activity this player is starting, so they hold the first board.
    @ObservationIgnored private var starting: UUID?
    /// Kept alive: a new observer can still read false during a call.
    @ObservationIgnored private let observer = GroupStateObserver()
    @ObservationIgnored private var screen: UIViewController?
    /// Whether `screen` has been put up yet.
    @ObservationIgnored private var presented = false
    @ObservationIgnored private var waited = 0

    private init() {}

    func listen() {
        guard listening == nil, !GameCenter.isAutomatedRun else { return }
        listening = Task { [weak self] in
            for await session in GroupSolveActivity.sessions() {
                self?.join(session)
            }
        }
    }

    /// Starts SharePlay with this puzzle: at once during a call, otherwise through Apple's sheet
    /// for choosing who.
    func start(_ puzzle: SharedPuzzle) {
        listen()
        let activity = GroupSolveActivity(puzzle: puzzle, id: UUID())
        starting = activity.id
        if observer.isEligibleForGroupSession {
            Task {
                let started = (try? await activity.activate()) ?? false
                if !started, starting == activity.id { starting = nil }
            }
        } else if let controller = try? GroupActivitySharingController(activity) {
            GameCenter.topViewController()?.present(controller, animated: true)
        } else {
            starting = nil
        }
    }

    /// Dev mode: the screen on one device, with nobody else.
    func practice(_ puzzle: SharedPuzzle) {
        reset()
        solve = GroupSolve(me: "me", puzzle: puzzle, starting: true)
        tasks = [clock()]
        show()
    }

    /// Runs this player's command; false when it couldn't be used.
    func perform(_ action: CanonicalBoardAction) -> Bool {
        guard !ended, var solve, !solve.session.completed else { return false }
        let messages = solve.play(action)
        let done = solve.session.completed
        self.solve = solve
        send(messages)
        if done { Haptics.shared.play(.solved) }
        return done || !messages.isEmpty
    }

    /// Leaves the activity and closes its screen. Others carry on.
    func close() {
        session?.leave()
        reset()
        screen?.dismiss(animated: true)
        screen = nil
        isShowing = false
    }

    /// The screen left without Leave, because something under it was dismissed.
    func screenGone() {
        if presented, let screen, screen.presentingViewController == nil { close() }
    }

    private func join(_ session: GroupSession<GroupSolveActivity>) {
        // A new activity takes the place of the last.
        self.session?.leave()
        reset()
        let puzzle = session.activity.puzzle
        let isStarter = starting == session.activity.id
        if isStarter { starting = nil }
        guard let solve = GroupSolve(me: session.localParticipant.id.uuidString, puzzle: puzzle, starting: isStarter) else {
            needsUpdate = true
            session.leave()
            show()
            return
        }
        let messenger = GroupSessionMessenger(session: session)
        self.session = session
        self.messenger = messenger
        self.solve = solve
        tasks = [
            Task { [weak self] in
                for await (message, context) in messenger.messages(of: GroupSolve.Message.self) {
                    self?.received(message, from: context.source.id.uuidString)
                }
            },
            Task { [weak self] in
                for await participants in session.$activeParticipants.values {
                    self?.changed(Set(participants.map { $0.id.uuidString }))
                }
            },
            Task { [weak self] in
                for await state in session.$state.values {
                    if case .invalidated = state { self?.finish() }
                }
            },
            clock(),
        ]
        session.join()
        show()
    }

    private func clock() -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    private func tick() {
        guard var solve, !ended else { return }
        if solve.isSynced {
            waited = 0
            solve.tick()
            self.solve = solve
            return
        }
        // Waiting for the board only counts once we are in the session.
        if let session, case .joined = session.state {} else { return }
        waited += 1
        if waited >= 15, solve.me == solve.players.min() {
            // Nobody has answered, so whoever held the board has gone: one player starts afresh.
            solve.restart()
            self.solve = solve
        } else if waited % 3 == 0 {
            send([.needState])
        }
    }

    private func changed(_ ids: Set<String>) {
        guard var solve else { return }
        let messages = solve.setPlayers(ids)
        self.solve = solve
        send(messages)
    }

    private func received(_ message: GroupSolve.Message, from sender: String) {
        guard var solve else { return }
        let wasDone = solve.session.completed
        let replies = solve.receive(message, from: sender)
        let done = solve.session.completed
        self.solve = solve
        send(replies)
        if done, !wasDone { Haptics.shared.play(.solved) }
    }

    /// One after another, so commands arrive in the order they were made.
    private func send(_ messages: [GroupSolve.Message]) {
        guard let messenger, !messages.isEmpty else { return }
        let previous = outbox
        outbox = Task {
            await previous?.value
            for message in messages {
                try? await messenger.send(message)
            }
        }
    }

    /// SharePlay ended: the board stays on show until it is closed.
    private func finish() {
        ended = true
        tasks.forEach { $0.cancel() }
        tasks = []
        messenger = nil
        session = nil
    }

    private func reset() {
        tasks.forEach { $0.cancel() }
        tasks = []
        outbox = nil
        session = nil
        messenger = nil
        solve = nil
        needsUpdate = false
        ended = false
        waited = 0
        input = BoardInput()
    }

    /// Shown from the top screen, so it opens over whatever sheet is up.
    private func show() {
        guard screen == nil else { return }
        let controller = UIHostingController(rootView: GroupSolveScreen().preferredColorScheme(.dark))
        controller.modalPresentationStyle = .fullScreen
        screen = controller
        presented = false
        isShowing = true
        Task {
            // Apple's share sheet may still be on its way out.
            for _ in 0..<100 {
                guard screen === controller else { return }
                if let top = GameCenter.topViewController(), !top.isBeingDismissed, !top.isBeingPresented,
                   !(top is GroupActivitySharingController) {
                    top.present(controller, animated: true)
                    presented = true
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
            if screen === controller { close() }
        }
    }
}
