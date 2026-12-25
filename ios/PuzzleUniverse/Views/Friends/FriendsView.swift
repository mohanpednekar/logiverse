import GameKit
import PuzzleCore
import SwiftUI

/// Friends and everything played with them. Opened from Profile, or by an invitation.
struct FriendsView: View {
    private var center: GameCenter { .shared }
    private var games: TurnMatches { .shared }
    @Environment(ProgressStore.self) private var store
    @State private var sheet: FriendSheet?
    @State private var race: LiveRaceController?
    @State private var offer = SharedPuzzle.random(kind: .sudoku, difficulty: .beginner)
    @State private var invite: GKInvite?
    @State private var visible = false
    /// Friend hints the player has looked at, so their text can stay on show.
    @State private var seenHints: Set<String> = []
    @State private var sharing = SkySharing.isOn
    @State private var sharingNote: String?
    @State private var visiting: FriendSky?
    @State private var loading: String?
    @State private var skyNote: String?

    private struct FriendSky: Identifiable {
        let id: String
        let sky: PublicSky
    }

    var body: some View {
        List {
            if center.isSignedIn {
                playSection
                gamesSection
                friendsSection
                // Apple's screens open over the game: navigation, no haptic.
                Section("Signed in as \(center.playerName)") {
                    Button("Leaderboards") { center.showLeaderboards() }
                        .accessibilityIdentifier("friends-leaderboards")
                    if #available(iOS 26.0, *) {
                        Button("Challenge friends") { center.showChallenges() }
                            .accessibilityIdentifier("friends-challenges")
                    }
                    Button("Achievements in Game Center") { center.showAchievements() }
                        .accessibilityIdentifier("friends-achievements")
                }
                if SkySharing.isAvailable { skySection }
            } else {
                Section {
                    Text("Sign in to Game Center in the Settings app to play with friends.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .clearsTabBar()
        .navigationTitle("Friends")
        .accessibilityIdentifier("friends-list")
        .task {
            center.authenticate()
            await center.loadFriends(asking: false)
            await games.refresh()
        }
        .refreshable { await games.refresh() }
        .task(id: center.isSignedIn) { sharing = SkySharing.isOn }
        .fullScreenCover(item: $visiting) { SkyView(sky: $0.sky) }
        // Only the Friends screen on show takes an invitation.
        .onAppear {
            visible = true
            center.friendsScreens += 1
            takeInvite()
        }
        .onDisappear {
            visible = false
            center.friendsScreens -= 1
        }
        .onChange(of: center.invite) { _, _ in
            if visible { takeInvite() }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .newGame(let friend): NewFriendGameSheet(friend: friend)
            case .race(let puzzle, let friend): TurnRaceScreen(puzzle: puzzle, purpose: .challenge(friend))
            case .reply(let game): TurnRaceScreen(puzzle: game.match.puzzle, purpose: .reply(game))
            case .help(let game): HelpAnswerScreen(match: game.match, item: game)
            case .matchmaker:
                MatchmakerView(invite: invite) { match in
                    invite = nil
                    sheet = nil
                    race = LiveRaceController(match: match, offer: offer)
                } onCancel: {
                    invite = nil
                    sheet = nil
                }
                .ignoresSafeArea()
            }
        }
        .fullScreenCover(isPresented: Binding(get: { race != nil }, set: { if !$0 { race = nil } })) {
            if let race { LiveRaceScreen(controller: race) }
        }
        .environment(\.startFriendGame, StartFriendGame { sheet = $0 })
    }

    private func takeInvite() {
        guard let incoming = center.invite else { return }
        center.invite = nil
        invite = incoming
        sheet = .matchmaker
    }

    private var playSection: some View {
        Section("Play live") {
            Picker("Puzzle", selection: Binding(get: { offer.kind }, set: { offer = .random(kind: $0, difficulty: offer.difficulty) })) {
                ForEach(PuzzleKind.releasedKindsV1) { Text($0.displayName).tag($0) }
            }
            Picker("Level", selection: Binding(get: { offer.difficulty }, set: { offer = .random(kind: offer.kind, difficulty: $0) })) {
                ForEach(SharedPuzzle.levels) { Text($0.displayName).tag($0) }
            }
            Button("Race: invite or find a player") {
                offer = .random(kind: offer.kind, difficulty: offer.difficulty)
                invite = nil
                sheet = .matchmaker
            }
            .accessibilityIdentifier("friends-race")
            Button("Solve together with SharePlay") {
                offer = .random(kind: offer.kind, difficulty: offer.difficulty)
                GroupPlay.shared.start(offer)
            }
            .accessibilityIdentifier("friends-group-solve")
        }
    }

    @ViewBuilder
    private var gamesSection: some View {
        if !games.items.isEmpty || games.failed {
            Section("Your games") {
                if games.failed {
                    Button("Couldn't load your games. Try again") { Task { await games.refresh() } }
                }
                ForEach(games.items) { item in
                    Button {
                        open(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.match.puzzle.kind.displayName) with \(item.opponentName)")
                                .foregroundStyle(.primary)
                            Text(status(item)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        if item.game.status == .ended || item.withdrawn {
                            Button("Remove", role: .destructive) { Task { await games.discard(item) } }
                        } else if item.sentByMe {
                            Button("Withdraw", role: .destructive) { Task { await games.discard(item) } }
                        } else if item.needsMe {
                            Button("Decline", role: .destructive) { Task { await games.discard(item) } }
                        }
                    }
                }
            }
        }
    }

    private func status(_ item: TurnMatches.Item) -> String {
        let match = item.match
        if item.withdrawn { return "Withdrawn" }
        if item.needsMe && item.sentByMe && !match.isFinished { return "They didn't play it. Tap to remove" }
        if item.game.status == .ended && !match.isFinished { return "Ended without an answer" }
        if match.mode == .help {
            if let text = item.hintText {
                if !item.sentByMe { return "You sent a hint" }
                return seenHints.contains(item.id) || UserDefaults.standard.bool(forKey: Self.hintKey(item))
                    ? "\(item.opponentName): \(text)" : "\(item.opponentName) sent a hint. Tap to see it"
            }
            return item.needsMe ? "Asks you for a hint" : "Waiting for a hint"
        }
        let mine = item.sentByMe ? match.creatorResult : match.responderResult
        let theirs = item.sentByMe ? match.responderResult : match.creatorResult
        func time(_ result: FriendMatch.Result?) -> String {
            guard let result else { return "no time" }
            return result.solved ? TimeInterval(result.seconds).clockString : "not solved"
        }
        if match.isFinished { return "You: \(time(mine)). \(item.opponentName): \(time(theirs))." }
        if item.needsMe { return "Your turn" }
        return "Waiting for \(item.opponentName)"
    }

    private static func hintKey(_ item: TurnMatches.Item) -> String { "friend.hint-noted.\(item.id)" }

    private func open(_ item: TurnMatches.Item) {
        if item.needsMe && item.sentByMe && !item.match.isFinished {
            Task { await games.discard(item) }
            return
        }
        switch item.match.mode {
        case .race:
            if item.needsMe && !item.sentByMe { sheet = .reply(item) }
        case .help:
            if item.needsMe && !item.sentByMe {
                sheet = .help(item)
            } else if item.sentByMe, item.match.hint != nil {
                // A friend's direction counts as a hint for records, like any other, and shows
                // only once it has been counted.
                let key = Self.hintKey(item)
                if !UserDefaults.standard.bool(forKey: key), let puzzle = item.match.puzzle.puzzle() {
                    store.noteFriendHint(puzzleID: puzzle.id)
                    UserDefaults.standard.set(true, forKey: key)
                    seenHints.insert(item.id)
                }
            }
        }
    }

    private var skySection: some View {
        Section {
            Toggle("Share my sky", isOn: Binding(get: { sharing }, set: { setSharing($0) }))
                .disabled(!store.reportsToFriends)
                .accessibilityIdentifier("friends-share-sky")
        } header: {
            Text("Sky")
        } footer: {
            Text(sharingNote ?? "Anyone playing Logiverse can see your reward days. Turning this off removes them.")
        }
    }

    private func setSharing(_ on: Bool) {
        sharing = on
        sharingNote = nil
        let sky = store.publicSky(today: store.currentGameDay)
        Task {
            let done = on ? await SkySharing.turnOn(sky) : await SkySharing.turnOff()
            // Turning on needs a signed-in player with a lasting ID.
            if on, !SkySharing.isOn { sharing = false }
            if !done {
                sharingNote = on ? "Couldn't share just now. Check that iCloud is signed in."
                    : "Couldn't remove it just now. It will try again."
            }
        }
    }

    private func visit(_ friend: GKPlayer) {
        loading = friend.gamePlayerID
        skyNote = nil
        Task {
            do {
                if let sky = try await SkySharing.sky(of: friend) {
                    visiting = FriendSky(id: friend.gamePlayerID, sky: sky)
                } else {
                    skyNote = "\(friend.displayName) hasn't shared a sky yet."
                }
            } catch {
                skyNote = "Couldn't load that sky. Try again."
            }
            loading = nil
        }
    }

    @ViewBuilder
    private var friendsSection: some View {
        Section("Send a friend a puzzle") {
            switch center.friendsAccess {
            case .notAsked:
                Button("Show my Game Center friends") {
                    Task { await center.loadFriends(asking: true) }
                }
                .accessibilityIdentifier("friends-allow")
            case .refused:
                Text("Friends are hidden. Allow them for Logiverse in the Settings app.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .allowed where center.friends.isEmpty:
                Text("No Game Center friends yet. Add some in the Settings app, under Game Center.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .allowed:
                ForEach(center.friends, id: \.gamePlayerID) { friend in
                    HStack {
                        Button { sheet = .newGame(friend) } label: {
                            HStack {
                                Label(friend.displayName, systemImage: "person.circle.fill")
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityHint("Sends them a puzzle")
                        if SkySharing.isAvailable {
                            // Looking at a sky is navigation, so no haptic.
                            Button { visit(friend) } label: {
                                if loading == friend.gamePlayerID { ProgressView() } else {
                                    Image(systemName: "sparkles").frame(width: 44, height: 44)
                                }
                            }
                            .disabled(loading != nil)
                            .accessibilityLabel("\(friend.displayName)'s sky")
                        }
                    }
                    .buttonStyle(.borderless)
                }
                if let skyNote {
                    Text(skyNote).font(.footnote).foregroundStyle(.secondary)
                }
            case .failed:
                Button("Couldn't load friends. Try again") {
                    Task { await center.loadFriends(asking: true) }
                }
            case .unknown:
                ProgressView()
            }
        }
    }
}

/// What the Friends screen has open.
enum FriendSheet: Identifiable {
    case newGame(GKPlayer)
    case race(SharedPuzzle, GKPlayer)
    case reply(TurnMatches.Item)
    case help(TurnMatches.Item)
    case matchmaker

    var id: String {
        switch self {
        case .newGame(let friend): "new-\(friend.gamePlayerID)"
        case .race(let puzzle, let friend): "race-\(puzzle.seed)-\(friend.gamePlayerID)"
        case .reply(let item): "reply-\(item.id)"
        case .help(let item): "help-\(item.id)"
        case .matchmaker: "matchmaker"
        }
    }
}

/// Lets a sheet hand over to another one.
struct StartFriendGame {
    let run: (FriendSheet) -> Void
}

private struct StartFriendGameKey: EnvironmentKey {
    static let defaultValue = StartFriendGame { _ in }
}

extension EnvironmentValues {
    var startFriendGame: StartFriendGame {
        get { self[StartFriendGameKey.self] }
        set { self[StartFriendGameKey.self] = newValue }
    }
}

/// Picks the puzzle for a friend: set a time for them to beat, or just send it.
struct NewFriendGameSheet: View {
    let friend: GKPlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.startFriendGame) private var start
    @State private var kind = PuzzleKind.sudoku
    @State private var level = Difficulty.beginner
    @State private var sending = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Puzzle", selection: $kind) {
                    ForEach(PuzzleKind.releasedKindsV1) { Text($0.displayName).tag($0) }
                }
                Picker("Level", selection: $level) {
                    ForEach(SharedPuzzle.levels) { Text($0.displayName).tag($0) }
                }
                Section {
                    if let pending = TurnRaceScreen.pendingChallenge(for: friend) {
                        Button("Finish the run you started") { start.run(.race(pending, friend)) }
                    } else {
                        Button("Play first, then send my time") {
                            start.run(.race(.random(kind: kind, difficulty: level), friend))
                        }
                    }
                    Button("Just send it") { send() }
                        .disabled(sending)
                    if failed { Text("Couldn't send. Try again.").font(.caption) }
                }
            }
            .navigationTitle(friend.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() {
        sending = true
        failed = false
        Task {
            let match = FriendMatch.race(.random(kind: kind, difficulty: level), from: GKLocalPlayer.local.gamePlayerID)
            if await TurnMatches.shared.send(match, to: friend) {
                Haptics.shared.play(.confirm)
                dismiss()
            } else {
                failed = true
            }
            sending = false
        }
    }
}

/// From an open puzzle: ask a friend for a hint, or send them the puzzle.
struct ShareWithFriendSheet: View {
    enum Action { case ask, send }

    let action: Action
    let puzzle: SharedPuzzle
    let board: [Int?]
    @Environment(\.dismiss) private var dismiss
    @State private var sending: String?
    @State private var failed = false
    private var center: GameCenter { .shared }

    var body: some View {
        NavigationStack {
            List {
                if center.friendsAccess == .notAsked {
                    Button("Show my Game Center friends") { Task { await center.loadFriends(asking: true) } }
                } else if center.friends.isEmpty {
                    Text("No Game Center friends to choose yet. Add some in the Settings app, under Game Center.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(center.friends, id: \.gamePlayerID) { friend in
                    Button {
                        send(to: friend)
                    } label: {
                        HStack {
                            Label(friend.displayName, systemImage: "person.circle.fill")
                            Spacer()
                            if sending == friend.gamePlayerID { ProgressView() }
                        }
                    }
                    .disabled(sending != nil)
                }
                if failed { Text("Couldn't send. Try again.").font(.caption) }
            }
            .navigationTitle(action == .ask ? "Ask a friend" : "Send this puzzle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { await center.loadFriends(asking: false) }
        }
        .presentationDetents([.medium, .large])
    }

    private func send(to friend: GKPlayer) {
        sending = friend.gamePlayerID
        failed = false
        Task {
            let me = GKLocalPlayer.local.gamePlayerID
            let match = action == .ask ? FriendMatch.help(puzzle, from: me, board: board) : FriendMatch.race(puzzle, from: me)
            if await TurnMatches.shared.send(match, to: friend) {
                Haptics.shared.play(.confirm)
                dismiss()
            } else {
                failed = true
            }
            sending = nil
        }
    }
}
