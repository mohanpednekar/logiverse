import SwiftUI
import PuzzleCore

@main
struct LogiverseWatchApp: App {
    var body: some Scene {
        WindowGroup { TinyPuzzleView() }
    }
}

private struct TinySave: Codable {
    let type: TinyPuzzle
    let session: GameSession
}

struct TinyPuzzleView: View {
    @AppStorage("tiny-puzzle-v1") private var saved = Data()
    @AppStorage("tiny-haptics") private var hapticsEnabled = true
    @State private var type: TinyPuzzle = .latin
    @State private var game: GameSession?
    @State private var onBoard = false
    @State private var loaded = false
    @State private var pendingType: TinyPuzzle?
    @State private var showRules = false
    @State private var haptics = WatchHaptics()
    @State private var selectedCell: Int?
    @FocusState private var crownFocused: Bool

    var body: some View {
        Group {
            if showRules {
                TinyRulesView(type: type) { showRules = false }
            } else if onBoard, let game {
                GeometryReader { proxy in
                    let boardHeight = max(0, proxy.size.height - 28)
                    let boardWidth = max(0, min(proxy.size.width - 4, boardHeight * 1.35))
                    VStack(spacing: 3) {
                        HStack(spacing: 3) {
                            Button { onBoard = false } label: {
                                Image(systemName: "chevron.backward")
                                    .frame(width: 20, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Puzzle menu")
                            Button { showRules = true } label: {
                                HStack(spacing: 2) {
                                    Text(type == .latin ? "Latin" : "Binary")
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                    Image(systemName: "info.circle").font(.caption2)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Puzzle rules")
                            Spacer(minLength: 1)
                            Text(game.completed ? "Solved!" : "\(filled(game))/\(game.puzzle.cellCount)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(game.completed ? Color.green : Color.secondary)
                                .accessibilityIdentifier("tiny-progress")
                            if game.completed {
                                Button { start(type) } label: {
                                    Image(systemName: "chevron.forward")
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Next")
                            } else {
                                Button(action: undo) {
                                    Image(systemName: "arrow.uturn.backward")
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Undo")
                                .disabled(!game.canUndo)
                            }
                        }
                        .font(.caption2)
                        TinyBoard(game: game, width: boardWidth, height: boardHeight, selectedCell: selectedCell, tap: tap)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .contentShape(Rectangle())
                    .focusable()
                    .focused($crownFocused)
                    .digitalCrownRotation(crownValue, from: 0, through: Double(symbols.count - 1),
                                          by: 1, sensitivity: .medium, isContinuous: true,
                                          isHapticFeedbackEnabled: hapticsEnabled)
                    .onAppear { crownFocused = true }
                    .highPriorityGesture(DragGesture(minimumDistance: 20).onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard abs(dx) > abs(dy) * 1.5 else { return }
                        if dx > 20 { onBoard = false }
                        else if dx < -20, !game.completed { undo() }
                    })
                }
            } else {
                VStack(spacing: 4) {
                    HStack {
                        Text("Tiny puzzles").font(.caption.weight(.semibold))
                        Spacer(minLength: 2)
                        Button { hapticsEnabled.toggle(); if hapticsEnabled { play(.toggle) } } label: {
                            Image(systemName: hapticsEnabled ? "waveform" : "waveform.slash")
                                .font(.caption)
                                .frame(width: 26, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hapticsEnabled ? "Turn haptics off" : "Turn haptics on")
                    }
                    if let game, !game.completed {
                        Button { onBoard = true } label: {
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
                            HStack(spacing: 4) {
                                Text(option.title)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .layoutPriority(1)
                                Spacer(minLength: 0)
                                Text("\(option.size)×\(option.size)").font(.caption2).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(Color.secondary.opacity(0.28), in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title)
                    }
                }
            }
        }
        .padding(.horizontal, 2)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let state = try? JSONDecoder().decode(TinySave.self, from: saved),
               state.session.puzzle.kind == state.type.kind,
               state.session.puzzle.size == state.type.size,
               state.session.entries.count == state.session.puzzle.cellCount {
                type = state.type
                game = state.session
            }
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

    private func filled(_ session: GameSession) -> Int {
        session.entries.compactMap { $0 }.count
    }

    private func start(_ next: TinyPuzzle, replacing: Bool = false) {
        type = next
        selectedCell = nil
        game = GameSession(puzzle: next.generate(seed: UInt64.random(in: 1...UInt64.max)))
        persist()
        onBoard = true
        play(replacing ? .destructive : .confirm)
    }

    private var symbols: [Int?] {
        type == .latin ? [nil, 1, 2, 3] : [nil, 1, 0]
    }

    private var crownValue: Binding<Double> {
        Binding {
            guard let game, let selectedCell, game.entries.indices.contains(selectedCell) else { return 0 }
            return Double(symbols.firstIndex(of: game.entries[selectedCell]) ?? 0)
        } set: { value in
            guard value.isFinite, let cell = selectedCell, var current = game,
                  current.entries.indices.contains(cell), !current.isGiven(cell) else { return }
            let index = Int(value.rounded())
            guard symbols.indices.contains(index) else { return }
            let previousGroups = current.completedGroups
            guard current.set(cell, to: symbols[index]) else { return }
            commitCell(current, cell: cell, previousGroups: previousGroups)
        }
    }

    private func tap(_ cell: Int) {
        guard var current = game else { return }
        let previousGroups = current.completedGroups
        guard type.tap(cell, session: &current) else { return }
        selectedCell = cell
        crownFocused = true
        commitCell(current, cell: cell, previousGroups: previousGroups)
    }

    private func commitCell(_ current: GameSession, cell: Int, previousGroups: Set<Int>) {
        game = current
        persist()
        let event: HapticEvent = current.completed ? .solved :
            current.conflicts.contains(cell) ? .conflict :
            !current.completedGroups.subtracting(previousGroups).isEmpty ? .lineComplete :
            current.entries[cell] == nil ? .clear : .place
        play(event)
    }

    private func undo() {
        guard var current = game, let cell = current.undo() else { return }
        selectedCell = cell
        crownFocused = true
        game = current
        persist()
        play(.undo)
    }

    private func persist() {
        guard let game, let data = try? JSONEncoder().encode(TinySave(type: type, session: game)) else { return }
        saved = data
    }

    private func play(_ event: HapticEvent) {
        guard hapticsEnabled else { return }
        haptics.play(event)
    }
}

/// The Watch help is a compact screen, not a scrolling system alert.
private struct TinyRulesView: View {
    let type: TinyPuzzle
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(type.title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("OK")
            }
            if type == .latin {
                HStack(spacing: 6) {
                    ForEach(1...3, id: \.self) { value in
                        Text("\(value)").font(.caption.weight(.bold))
                            .frame(width: 20, height: 20)
                            .background(Color.secondary.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            } else {
                HStack(spacing: 7) {
                    Image(systemName: "sun.max.fill").foregroundStyle(.yellow)
                    Image(systemName: "moon.fill").foregroundStyle(.cyan)
                    Image(systemName: "sun.max.fill").foregroundStyle(.yellow)
                    Image(systemName: "moon.fill").foregroundStyle(.cyan)
                }
                .font(.caption)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
            Text(type == .latin ? "Use 1–3 once per row and column." :
                    "2 suns + 2 moons per row/column. No duplicate lines.")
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

private struct TinyBoard: View {
    let game: GameSession
    let width: CGFloat
    let height: CGFloat
    let selectedCell: Int?
    let tap: (Int) -> Void

    var body: some View {
        let n = game.puzzle.size
        let gap: CGFloat = 2
        let cellWidth = max(1, (width - CGFloat(n - 1) * gap) / CGFloat(n))
        let cellHeight = max(1, (height - CGFloat(n - 1) * gap) / CGFloat(n))
        let cell = min(cellWidth, cellHeight)
        let conflicts = game.conflicts
        VStack(spacing: gap) {
            ForEach(0..<n, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<n, id: \.self) { col in
                        let index = row * n + col
                        let value = game.entries[index]
                        let given = game.isGiven(index)
                        let conflict = conflicts.contains(index)
                        let selected = index == selectedCell && !game.completed
                        Button { tap(index) } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(given ? Color.secondary.opacity(0.34) : Color.accentColor.opacity(0.22))
                                RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(conflict ? Color.orange : selected ? Color.cyan : Color.accentColor.opacity(given ? 0.1 : 0.45), lineWidth: conflict || selected ? 2 : 1)
                                if let value {
                                    if game.puzzle.kind == .takuzu {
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
                        .disabled(given || game.completed)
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
        .accessibilityLabel(game.puzzle.kind == .takuzu ? "Two suns and two moons per line; no identical lines" : "Each row and column contains 1, 2, 3")
    }

    private func symbol(_ value: Int?) -> String {
        guard let value else { return "Empty" }
        return game.puzzle.kind == .takuzu ? (value == 1 ? "Sun" : "Moon") : String(value)
    }
}
