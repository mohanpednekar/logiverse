import SwiftUI
import PuzzleCore

@main
struct LogiverseWatchApp: App {
    var body: some Scene {
        WindowGroup {
            if WatchPracticeAccess.isAllowed {
                TinyPuzzleView()
            } else if WatchPracticeAccess.onlineEnabled && !WatchPracticeAccess.isForcedLocked {
                CanonicalTinyPuzzleView()
            } else {
                WatchOnlineUnavailableView()
            }
        }
    }
}

/// Legacy Watch practice is independent and never mounted when canonical
/// online mode is active. The online route uses a separate phone relay.
private enum WatchPracticeAccess {
    static var onlineEnabled: Bool {
        #if LOGIVERSE_DEV_MODE
        CanonicalOnlineRollout.isEnabled
        #else
        false
        #endif
    }
    static var isForcedLocked: Bool {
        #if DEBUG
        // Test may only tighten the gate, never bypass an enabled online rollout.
        ProcessInfo.processInfo.arguments.contains("-canonical-watch-lock")
        #else
        false
        #endif
    }
    static var isAllowed: Bool {
        CanonicalOnlineRollout.allowsLocalWatchPractice(
            onlineEnabled: onlineEnabled, forceLock: isForcedLocked)
    }
}

private struct WatchOnlineUnavailableView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Continue on iPhone")
                .font(.headline)
                .accessibilityIdentifier("tiny-online-locked")
            Text("Online Watch play isn't available yet. Your tiny puzzles are saved here.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        // Read-only status. No login, purchase, haptic, or hidden offline action.
    }
}

/// Same large board and gesture-first tools, exclusively from the acknowledged
/// paired-phone presentation. No optimistic edits or local save.
private struct CanonicalTinyPuzzleView: View {
    @State private var client = CanonicalWatchClient()
    @State private var onBoard = false
    @State private var showRules = false
    @State private var pendingType: TinyPuzzle?
    @State private var selectedCell: Int?
    @State private var haptics = WatchHaptics()
    @AppStorage("tiny-haptics") private var hapticsEnabled = true // presentation preference only
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var crownFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let board = client.practice?.board, showRules {
                    TinyRulesView(type: board.type)
                } else if let board = client.practice?.board, onBoard {
                    boardScreen(board)
                } else if client.practice != nil {
                    menu
                } else {
                    VStack(spacing: 8) {
                        Text(client.connectionMessage).font(.caption).multilineTextAlignment(.center)
                        if client.busy { ProgressView() }
                        else {
                            Button("Reconnect") { client.reconnect() }
                                .accessibilityIdentifier("tiny-online-reconnect")
                        }
                    }
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("tiny-online-connection")
                }
            }
            .toolbar {
                if showRules {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showRules = false; onBoard = false } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("OK")
                    }
                } else if onBoard, let board = client.practice?.board {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { leaveBoard(board) } label: { Image(systemName: "chevron.backward") }
                            .accessibilityLabel("Puzzle menu").disabled(client.busy)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if board.completed {
                            Button { begin(board.type, replace: false) } label: { Image(systemName: "chevron.forward") }
                                .accessibilityLabel("Next").disabled(!client.canAct)
                        } else {
                            Button { act(.undo) } label: {
                                HStack(spacing: 2) {
                                    Image(systemName: "arrow.uturn.backward")
                                    if board.nextUndoPenalty > 0 { Text("+\(board.nextUndoPenalty)s").font(.caption2.monospacedDigit()) }
                                }
                            }
                            .accessibilityIdentifier("tiny-undo")
                            .accessibilityLabel(board.nextUndoPenalty > 0 ? "Undo, adds \(board.nextUndoPenalty) seconds" : "Undo")
                            .disabled(!client.canAct || !board.canUndo)
                        }
                    }
                }
            }
        }
        .task { client.activate() }
        .onDisappear { client.suspend() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { client.activate() }
            else { client.suspend(); onBoard = false; showRules = false; pendingType = nil }
        }
        .onChange(of: client.practice == nil) { _, absent in
            if absent { onBoard = false; showRules = false; selectedCell = nil; pendingType = nil }
        }
        .task(id: onBoard && scenePhase == .active && !showRules) {
            guard onBoard, scenePhase == .active, !showRules else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard !Task.isCancelled, onBoard, !showRules else { return }
                if client.canAct, let board = client.practice?.board, board.clockStarted, !board.completed {
                    client.perform(.checkpoint)
                }
            }
        }
        .confirmationDialog("Replace unfinished puzzle?", isPresented: Binding(
            get: { pendingType != nil }, set: { if !$0 { pendingType = nil } }), titleVisibility: .visible) {
                Button("Start new", role: .destructive) {
                    if let type = pendingType { begin(type, replace: true) }
                    pendingType = nil
                }
                Button("Cancel", role: .cancel) { pendingType = nil }
            }
    }

    private var menu: some View {
        ScrollView {
            VStack(spacing: 4) {
                if client.practice?.board?.completed == false {
                    Button("Resume") {
                        client.perform(.resume) { if $0 { selectedCell = nil; onBoard = true } }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!client.canAct)
                }
                ForEach(TinyPuzzle.allCases) { type in
                    Button {
                        if client.practice?.board?.completed == false { pendingType = type }
                        else { begin(type, replace: false) }
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(type.title).font(.caption2.weight(.semibold)).lineLimit(1)
                            let count = client.practice?.solved[type] ?? 0
                            Text(count > 0 ? "\(type.size)×\(type.size) · \(count) solved" : "\(type.size)×\(type.size)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .padding(.horizontal, 8)
                        .background(Color.secondary.opacity(0.28), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(type.title)
                    .disabled(!client.canAct)
                }
                Button { hapticsEnabled.toggle() } label: {
                    Label(hapticsEnabled ? "Haptics on" : "Haptics off", systemImage: hapticsEnabled ? "waveform" : "waveform.slash")
                        .font(.caption2)
                }.buttonStyle(.plain)
            }
        }
        .navigationTitle("Tiny puzzles")
    }

    private func boardScreen(_ board: CanonicalTinyPresentation.Board) -> some View {
        GeometryReader { proxy in
            let footer: CGFloat = 20
            let height = max(0, proxy.size.height - footer - 2)
            let width = max(0, min(proxy.size.width - 4, height * 1.35))
            VStack(spacing: 2) {
                TinyBoard(display: .init(board), width: width, height: height, selectedCell: selectedCell, tap: { cell in
                    guard client.canAct else { return }
                    selectedCell = cell
                    crownFocused = true
                    act(.tap(cell))
                })
                .disabled(!client.canAct)
                HStack(spacing: 3) {
                    Button {
                        if board.completed { showRules = true }
                        else { client.perform(.pause) { if $0 { showRules = true } } }
                    } label: { Label(board.type.title, systemImage: "info.circle").lineLimit(1) }
                    .buttonStyle(.plain).disabled(client.busy)
                    .accessibilityLabel("Puzzle rules")
                    Spacer(minLength: 1)
                    if client.busy { ProgressView().controlSize(.mini) }
                    else if board.completed { Text("Solved!").foregroundStyle(.green) }
                    else {
                        let seconds = Int(min(max(0, board.elapsed), 2_000_000_000))
                        Text("\(seconds / 60):\(String(format: "%02d", seconds % 60))")
                            .accessibilityIdentifier("tiny-time")
                    }
                }.font(.caption2.monospacedDigit()).frame(width: width, height: footer)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .focusable().focused($crownFocused)
            .digitalCrownRotation(Binding(get: {
                guard let cell = selectedCell, board.entries.indices.contains(cell) else { return 0 }
                return Double(board.type.symbols.firstIndex(of: board.entries[cell]) ?? 0)
            }, set: { value in
                guard client.canAct, value.isFinite, let cell = selectedCell, board.entries.indices.contains(cell),
                      !board.given.contains(cell) else { return }
                let index = Int(value.rounded())
                guard board.type.symbols.indices.contains(index), board.entries[cell] != board.type.symbols[index] else { return }
                act(.set(cell, board.type.symbols[index]))
            }), from: 0, through: Double(board.type.symbols.count - 1), by: 1, sensitivity: .medium,
               isContinuous: true, isHapticFeedbackEnabled: false)
            .onAppear { crownFocused = true }
            .highPriorityGesture(DragGesture(minimumDistance: 20).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                if value.translation.width > 20 { leaveBoard(board) }
                else if value.translation.width < -20, board.canUndo { act(.undo) }
            })
        }.padding(.horizontal, 2)
    }

    private func begin(_ type: TinyPuzzle, replace: Bool) {
        client.perform(.begin(type, replace: replace)) { accepted in
            guard accepted else { return }
            selectedCell = nil
            onBoard = true
            if hapticsEnabled { haptics.play(replace ? .destructive : .confirm) }
        }
    }

    private func leaveBoard(_ board: CanonicalTinyPresentation.Board) {
        if board.completed { onBoard = false; selectedCell = nil }
        else if client.canAct {
            client.perform(.pause) { if $0 { onBoard = false; selectedCell = nil } }
        }
    }

    private func act(_ action: CanonicalWatchOperation.Action) {
        let before = client.practice?.board?.completed
        client.perform(action) { accepted in
            guard accepted, hapticsEnabled else { return }
            if before == false, client.practice?.board?.completed == true { haptics.play(.solved) }
            else if case .undo = action { haptics.play(.undo) }
            else { haptics.play(.place) }
        }
    }
}

private struct TinySave: Codable {
    let type: TinyPuzzle
    let session: GameSession
}

private struct TinyPuzzleView: View {
    // Watch-only legacy practice data. No app group, import, account identity or shared ledger.
    @AppStorage("tiny-puzzle-v1") private var saved = Data()
    @AppStorage("tiny-haptics") private var hapticsEnabled = true
    /// Boards solved per type, kept on the Watch only (raw value -> count).
    @AppStorage("tiny-solved-v1") private var solvedData = Data()
    @State private var type: TinyPuzzle = .latin
    @State private var game: GameSession?
    @State private var onBoard = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var clockArmed = false
    private var watchClockRunning: Bool {
        guard scenePhase == .active, onBoard, !showRules, clockArmed,
              let game, !game.completed else { return false }
        return ClockStart.isRunning(game)
    }
    @State private var loaded = false
    @State private var pendingType: TinyPuzzle?
    @State private var showRules = false
    @State private var haptics = WatchHaptics()
    /// What the last change meant for the rules, waiting to be felt (see `commitCell`).
    @State private var verdict: Task<Void, Never>?
    /// The cell being stepped through its values, and the lines complete before the first step.
    @State private var stepping: (cell: Int, groups: Set<Int>)?
    @State private var selectedCell: Int?
    @FocusState private var crownFocused: Bool

    var body: some View {
        // The board, rules and menu share one navigation bar, so the buttons sit in the row beside
        // the clock instead of an extra header line under it.
        NavigationStack {
            Group {
                if showRules {
                    TinyRulesView(type: type)
                } else if onBoard, let game {
                    boardScreen(game)
                } else {
                    menuScreen
                }
            }
            .toolbar { toolbarItems }
        }
        .onAppear {
            guard WatchPracticeAccess.isAllowed, !loaded else { return }
            loaded = true
            if let state = try? JSONDecoder().decode(TinySave.self, from: saved),
               state.session.puzzle.kind == state.type.kind,
               state.session.puzzle.size == state.type.size,
               state.session.entries.count == state.session.puzzle.cellCount {
                type = state.type
                game = state.session
            }
        }
        .task(id: watchClockRunning) {
            guard WatchPracticeAccess.isAllowed, watchClockRunning else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard !Task.isCancelled, WatchPracticeAccess.isAllowed, watchClockRunning, var current = game else { return }
                current.elapsed += 1
                game = current
                persist()
                play(.clockTick)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { interruptClock() }
        }
        .onChange(of: showRules) { _, presented in
            if presented { interruptClock() }
        }
        .confirmationDialog("Replace unfinished puzzle?", isPresented: Binding(
            get: { pendingType != nil },
            set: { if !$0 { pendingType = nil } }
        ), titleVisibility: .visible) {
            Button("Start new", role: .destructive) {
                if let next = pendingType { start(next, replacing: true) }
                pendingType = nil
            }
            Button("Cancel", role: .cancel) { pendingType = nil }
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if showRules {
            ToolbarItem(placement: .topBarLeading) {
                Button { showRules = false } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("OK")
            }
        } else if onBoard, let game {
            ToolbarItem(placement: .topBarLeading) {
                Button { onBoard = false } label: { Image(systemName: "chevron.backward") }
                    .accessibilityLabel("Puzzle menu")
            }
            ToolbarItem(placement: .topBarTrailing) {
                if game.completed {
                    Button { start(type) } label: { Image(systemName: "chevron.forward") }
                        .accessibilityLabel("Next")
                } else {
                    Button(action: undo) {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.uturn.backward")
                            if game.nextUndoPenaltySeconds > 0 {
                                Text("+\(game.nextUndoPenaltySeconds)s").font(.caption2.monospacedDigit())
                            }
                        }
                    }
                    .accessibilityLabel(game.nextUndoPenaltySeconds > 0
                        ? "Undo, adds \(game.nextUndoPenaltySeconds) \(game.nextUndoPenaltySeconds == 1 ? "second" : "seconds")" : "Undo")
                    .accessibilityIdentifier("tiny-undo")
                    .disabled(!game.canUndo)
                }
            }
        }
    }

    private func boardScreen(_ game: GameSession) -> some View {
        GeometryReader { proxy in
            let footer: CGFloat = 20
            let boardHeight = max(0, proxy.size.height - footer - 2)
            let boardWidth = max(0, min(proxy.size.width - 4, boardHeight * 1.35))
            VStack(spacing: 2) {
                TinyBoard(game: game, width: boardWidth, height: boardHeight, selectedCell: selectedCell, tap: tap)
                HStack(spacing: 3) {
                    Button { showRules = true } label: {
                        HStack(spacing: 2) {
                            Text(type.title)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Image(systemName: "info.circle").font(.caption2)
                        }
                        .frame(minHeight: footer)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Puzzle rules")
                    Spacer(minLength: 1)
                    Text(game.completed ? "Solved!" : progressText(game))
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(game.completed ? Color.green : Color.secondary)
                        .accessibilityIdentifier("tiny-progress")
                    if game.effectiveElapsed > 0 || (!game.completed && ClockStart.isRunning(game)) {
                        Text(timeText(game.effectiveElapsed)).font(.caption2.monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .accessibilityLabel("Time \(timeText(game.effectiveElapsed))")
                            .accessibilityIdentifier("tiny-time")
                    }
                }
                .frame(width: boardWidth, height: footer)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .focusable()
            .focused($crownFocused)
            .digitalCrownRotation(crownValue, from: 0, through: Double(symbols.count - 1),
                                  by: 1, sensitivity: .medium, isContinuous: true,
                                  isHapticFeedbackEnabled: hapticsEnabled)
            .onAppear { crownFocused = true }
            // Opening the menu or the rules leaves the board: its verdict goes with it.
            .onDisappear { verdict?.cancel(); verdict = nil; stepping = nil }
            .highPriorityGesture(DragGesture(minimumDistance: 20).onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.5 else { return }
                if dx > 20 { onBoard = false }
                else if dx < -20, !game.completed { undo() }
            })
        }
        .padding(.horizontal, 2)
    }

    private var menuScreen: some View {
        ScrollView {
            VStack(spacing: 4) {
                if let game, !game.completed {
                    Button {
                    guard WatchPracticeAccess.isAllowed else { return }
                    onBoard = true
                    clockArmed = true
                } label: {
                        Text("Resume").font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(Color.accentColor.opacity(0.45), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(TinyPuzzle.allCases) { option in
                    Button {
                        if let game, !game.completed { pendingType = option }
                        else { start(option) }
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(option.title)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(menuDetail(option))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .background(Color.secondary.opacity(0.28), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.title)
                }
                Button {
                    guard WatchPracticeAccess.isAllowed else { return }
                    hapticsEnabled.toggle()
                    if hapticsEnabled { play(.toggle) }
                } label: {
                    Label(hapticsEnabled ? "Haptics on" : "Haptics off",
                          systemImage: hapticsEnabled ? "waveform" : "waveform.slash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hapticsEnabled ? "Turn haptics off" : "Turn haptics on")
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle("Tiny puzzles")
    }

    private func progressText(_ session: GameSession) -> String {
        let progress = type.progress(session)
        return type == .queens ? "\(progress.done)/\(progress.total) queens" : "\(progress.done)/\(progress.total)"
    }

    /// Once play has begun, an interruption must hide the board. The existing
    /// Resume row restores it and starts the clock together, without a fresh attempt.
    private func interruptClock() {
        clockArmed = false
        if let game, !game.completed, ClockStart.isRunning(game) { onBoard = false }
        persist()
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.isFinite ? min(max(0, seconds), 2_000_000_000_000) : 0)
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    private var solvedCounts: [String: Int] {
        (try? JSONDecoder().decode([String: Int].self, from: solvedData)) ?? [:]
    }

    private func menuDetail(_ option: TinyPuzzle) -> String {
        let size = "\(option.size)×\(option.size)"
        let solved = solvedCounts[option.rawValue] ?? 0
        return solved > 0 ? "\(size) · \(solved) solved" : size
    }

    private func recordSolve(_ solvedType: TinyPuzzle) {
        guard WatchPracticeAccess.isAllowed else { return }
        var counts = solvedCounts
        counts[solvedType.rawValue, default: 0] += 1
        if let data = try? JSONEncoder().encode(counts) { solvedData = data }
    }

    private func start(_ next: TinyPuzzle, replacing: Bool = false) {
        guard WatchPracticeAccess.isAllowed else { return }
        verdict?.cancel()
        stepping = nil
        type = next
        selectedCell = nil
        game = GameSession(puzzle: next.generate(seed: UInt64.random(in: 1...UInt64.max)))
        persist()
        onBoard = true
        clockArmed = false // first actual move starts the clock
        play(replacing ? .destructive : .confirm)
    }

    private var symbols: [Int?] { type.symbols }

    private var crownValue: Binding<Double> {
        Binding {
            guard let game, let selectedCell, game.entries.indices.contains(selectedCell) else { return 0 }
            return Double(symbols.firstIndex(of: game.entries[selectedCell]) ?? 0)
        } set: { value in
            guard WatchPracticeAccess.isAllowed, value.isFinite, let cell = selectedCell, var current = game,
                  current.entries.indices.contains(cell), !current.isGiven(cell) else { return }
            let index = Int(value.rounded())
            guard symbols.indices.contains(index) else { return }
            let previousGroups = current.completedGroups
            guard current.set(cell, to: symbols[index]) else { return }
            commitCell(current, cell: cell, previousGroups: previousGroups, byCrown: true)
        }
    }

    private func tap(_ cell: Int) {
        guard WatchPracticeAccess.isAllowed, var current = game else { return }
        let previousGroups = current.completedGroups
        guard type.tap(cell, session: &current) else { return }
        selectedCell = cell
        crownFocused = true
        commitCell(current, cell: cell, previousGroups: previousGroups)
    }

    /// Taps and the crown both step a cell through its values, so most values are only on the way
    /// to the one the player wants. The touch is felt at once (the crown has its own detents); a
    /// broken rule or a finished line is felt once the player stops there.
    private func commitCell(_ current: GameSession, cell: Int, previousGroups: Set<Int>, byCrown: Bool = false) {
        guard WatchPracticeAccess.isAllowed else { return }
        verdict?.cancel()
        let justSolved = current.completed && game?.completed == false
        clockArmed = !current.completed
        game = current
        persist()
        if justSolved { recordSolve(type) }
        if current.completed {
            play(.solved)
            return
        }
        if !byCrown {
            // A queens cross is a note, not a fill, as on the phone.
            play(current.entries[cell] == nil ? .clear : type == .queens && current.entries[cell] == 0 ? .mark : .place)
        }
        // Lines that only come back as a wrong value goes away aren't newly finished.
        let groups = stepping.map { $0.cell == cell ? $0.groups : previousGroups } ?? previousGroups
        stepping = (cell, groups)
        let meaning: HapticEvent? = current.conflicts.contains(cell) ? .conflict :
            !current.completedGroups.subtracting(groups).isEmpty ? .lineComplete : nil
        verdict = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, onBoard, !showRules else { return }
            stepping = nil
            if let meaning { play(meaning) }
        }
    }

    private func undo() {
        guard WatchPracticeAccess.isAllowed, var current = game, let cell = current.undo() else { return }
        verdict?.cancel()
        stepping = nil
        selectedCell = cell
        crownFocused = true
        clockArmed = true
        game = current
        persist()
        play(.undo)
    }

    private func persist() {
        guard WatchPracticeAccess.isAllowed, let game, let data = try? JSONEncoder().encode(TinySave(type: type, session: game)) else { return }
        saved = data
    }

    private func play(_ event: HapticEvent) {
        guard WatchPracticeAccess.isAllowed, hapticsEnabled else { return }
        haptics.play(event)
    }
}

/// The Watch help is a compact screen, not a scrolling system alert.
private struct TinyRulesView: View {
    let type: TinyPuzzle

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(type.title)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            TinyRulesPicture(type: type)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Text(Self.rule(for: type))
                .font(.caption2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tiny-rules-description")
            Divider()
            Text("Tap to cycle · Crown to edit")
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("tiny-rules-edit")
            HStack {
                Label("Undo", systemImage: "arrow.left")
                Spacer(minLength: 2)
                Text("Menu →")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tiny-rules-swipe")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 2)
    }

    static func rule(for type: TinyPuzzle) -> String {
        switch type {
        case .latin: "Use 1–3 once per row and column."
        case .binary: "2 suns + 2 moons per row/column. No duplicate lines."
        case .magic: "Use 1–9 once. Rows, columns and diagonals sum to 15."
        case .queens: "5 queens: one per row and column, none on a shared diagonal."
        }
    }
}

private struct TinyRulesPicture: View {
    let type: TinyPuzzle

    var body: some View {
        switch type {
        case .latin, .magic:
            HStack(spacing: 6) {
                ForEach(type == .latin ? [1, 2, 3] : [2, 7, 6], id: \.self) { value in
                    Text("\(value)").font(.caption.weight(.bold))
                        .frame(width: 20, height: 20)
                        .background(Color.secondary.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                }
                if type == .magic {
                    Text("= 15").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
        case .binary:
            HStack(spacing: 7) {
                Image(systemName: "sun.max.fill").foregroundStyle(.yellow)
                Image(systemName: "moon.fill").foregroundStyle(.cyan)
                Image(systemName: "sun.max.fill").foregroundStyle(.yellow)
                Image(systemName: "moon.fill").foregroundStyle(.cyan)
            }
            .font(.caption)
        case .queens:
            HStack(spacing: 7) {
                Image(systemName: "crown.fill").foregroundStyle(.yellow)
                Image(systemName: "xmark").foregroundStyle(.secondary)
                Image(systemName: "xmark").foregroundStyle(.secondary)
                Image(systemName: "crown.fill").foregroundStyle(.yellow)
            }
            .font(.caption)
        }
    }
}

private struct TinyBoardDisplay {
    let kind: PuzzleKind
    let size: Int
    let entries: [Int?]
    let given: Set<Int>
    let conflicts: Set<Int>
    let completed: Bool
    init(_ game: GameSession) {
        kind = game.puzzle.kind; size = game.puzzle.size; entries = game.entries
        given = Set(game.puzzle.givens.indices.filter { game.isGiven($0) })
        conflicts = game.conflicts; completed = game.completed
    }
    init(_ board: CanonicalTinyPresentation.Board) {
        kind = board.type.kind; size = board.type.size; entries = board.entries
        given = board.given; conflicts = board.conflicts; completed = board.completed
    }
}

private struct TinyBoard: View {
    let display: TinyBoardDisplay
    let width: CGFloat
    let height: CGFloat
    let selectedCell: Int?
    let tap: (Int) -> Void

    init(game: GameSession, width: CGFloat, height: CGFloat, selectedCell: Int?, tap: @escaping (Int) -> Void) {
        self.init(display: .init(game), width: width, height: height, selectedCell: selectedCell, tap: tap)
    }
    init(display: TinyBoardDisplay, width: CGFloat, height: CGFloat, selectedCell: Int?, tap: @escaping (Int) -> Void) {
        self.display = display; self.width = width; self.height = height; self.selectedCell = selectedCell; self.tap = tap
    }

    var body: some View {
        let n = display.size
        let gap: CGFloat = 2
        let cellWidth = max(1, (width - CGFloat(n - 1) * gap) / CGFloat(n))
        let cellHeight = max(1, (height - CGFloat(n - 1) * gap) / CGFloat(n))
        let cell = min(cellWidth, cellHeight)
        let conflicts = display.conflicts
        VStack(spacing: gap) {
            ForEach(0..<n, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<n, id: \.self) { col in
                        let index = row * n + col
                        let value = display.entries[index]
                        let given = display.given.contains(index)
                        let conflict = conflicts.contains(index)
                        let selected = index == selectedCell && !display.completed
                        Button { tap(index) } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(given ? Color.secondary.opacity(0.34) : Color.accentColor.opacity(0.22))
                                RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(conflict ? Color.orange : selected ? Color.cyan : Color.accentColor.opacity(given ? 0.1 : 0.45), lineWidth: conflict || selected ? 2 : 1)
                                if let value {
                                    if display.kind == .queens {
                                        Image(systemName: value == 1 ? "crown.fill" : "xmark")
                                            .foregroundStyle(value == 1 ? Color.yellow : Color.secondary)
                                            .font(.system(size: cell * (value == 1 ? 0.46 : 0.32), weight: .semibold))
                                    } else if display.kind == .takuzu {
                                        Image(systemName: value == 1 ? "sun.max.fill" : "moon.fill")
                                            .foregroundStyle(value == 1 ? Color.yellow : Color.cyan)
                                            .font(.system(size: cell * 0.43, weight: .semibold))
                                    } else {
                                        Text("\(value)").font(.system(size: cell * 0.53, weight: given ? .bold : .medium, design: .rounded))
                                    }
                                } else {
                                    Circle().fill(Color.secondary.opacity(0.3)).frame(width: 4, height: 4)
                                }
                            }
                            .frame(width: cellWidth, height: cellHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(given || display.completed)
                        .accessibilityLabel("Row \(row + 1), column \(col + 1)")
                        .accessibilityValue(symbol(value) + (given ? ", given" : "") + (conflict ? ", conflict" : ""))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("tiny-cell-\(index)")
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(boardLabel)
    }

    private var boardLabel: String {
        switch display.kind {
        case .takuzu: "Two suns and two moons per line; no identical lines"
        case .magicSquare: "Each number from 1 to 9 once; every row, column and diagonal adds up to 15"
        case .queens: "Five queens, one in each row and column, none sharing a diagonal"
        default: "Each row and column contains 1, 2, 3"
        }
    }

    private func symbol(_ value: Int?) -> String {
        guard let value else { return "Empty" }
        switch display.kind {
        case .takuzu: return value == 1 ? "Sun" : "Moon"
        case .queens: return value == 1 ? "Queen" : "Cross"
        default: return String(value)
        }
    }
}
