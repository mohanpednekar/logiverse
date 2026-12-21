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

    var body: some View {
        Group {
            if onBoard, let game {
                GeometryReader { proxy in
                    let n = game.puzzle.size
                    let side = max(0, min(proxy.size.width - 2, proxy.size.height - 47))
                    VStack(spacing: 3) {
                        HStack(spacing: 4) {
                            Button { showRules = true } label: {
                                HStack(spacing: 2) {
                                    Text(type.title).font(.caption2.weight(.semibold)).lineLimit(1)
                                    Image(systemName: "info.circle").font(.caption2)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Puzzle rules")
                            Spacer(minLength: 2)
                            Text(game.completed ? "Solved!" : "\(filled(game))/\(game.puzzle.cellCount)")
                                .font(.caption2.monospacedDigit()).foregroundStyle(game.completed ? Color.green : Color.secondary)
                                .accessibilityIdentifier("tiny-progress")
                        }
                        TinyBoard(game: game, side: side, tap: tap)
                            .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                                let dx = value.translation.width
                                let dy = value.translation.height
                                guard abs(dx) > abs(dy) * 1.5 else { return }
                                if dx > 20 { onBoard = false }
                                else if dx < -20, !game.completed { undo() }
                            })
                        HStack(spacing: 4) {
                            Button { onBoard = false } label: {
                                Image(systemName: "chevron.backward")
                                    .frame(width: 44, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Puzzle menu")
                            .buttonStyle(.plain)
                            Spacer(minLength: 0)
                            if game.completed {
                                Button { start(type) } label: {
                                    Label("Next", systemImage: "chevron.forward")
                                        .labelStyle(.titleAndIcon)
                                        .font(.caption2.weight(.semibold))
                                        .frame(minHeight: 24)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Button(action: undo) {
                                    Image(systemName: "arrow.uturn.backward")
                                        .frame(width: 44, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("Undo")
                                .buttonStyle(.plain)
                                .disabled(!game.canUndo)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            } else {
                VStack(spacing: 5) {
                    Text("Tiny puzzles").font(.headline).foregroundStyle(.primary)
                    if let game, !game.completed {
                        Button { onBoard = true } label: {
                            Text("Resume").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent)
                    }
                    ForEach(TinyPuzzle.allCases) { option in
                        Button {
                            if let game, !game.completed { pendingType = option }
                            else { start(option) }
                        } label: {
                            HStack(spacing: 5) {
                                Text(option.title)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .layoutPriority(1)
                                Spacer(minLength: 0)
                                Text("\(option.size)×\(option.size)").font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 34)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(option.title)
                    }
                    Button { hapticsEnabled.toggle(); if hapticsEnabled { play(.toggle) } } label: {
                        Image(systemName: hapticsEnabled ? "waveform" : "waveform.slash")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(hapticsEnabled ? "Turn haptics off" : "Turn haptics on")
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
        .alert(type.title, isPresented: $showRules) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(type.instruction + "\n\nSwipe right for menu. Swipe left to undo.")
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
        game = GameSession(puzzle: next.generate(seed: UInt64.random(in: 1...UInt64.max)))
        persist()
        onBoard = true
        play(replacing ? .destructive : .confirm)
    }

    private func tap(_ cell: Int) {
        guard var current = game else { return }
        let oldGroups = current.completedGroups
        guard type.tap(cell, session: &current) else { return }
        game = current
        persist()
        let event: HapticEvent = current.completed ? .solved :
            current.conflicts.contains(cell) ? .conflict :
            !current.completedGroups.subtracting(oldGroups).isEmpty ? .lineComplete :
            current.entries[cell] == nil ? .clear : .place
        play(event)
    }

    private func undo() {
        guard var current = game, current.undo() != nil else { return }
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

private struct TinyBoard: View {
    let game: GameSession
    let side: CGFloat
    let tap: (Int) -> Void

    var body: some View {
        let n = game.puzzle.size
        let gap: CGFloat = 2
        let cell = max(1, (side - CGFloat(n - 1) * gap) / CGFloat(n))
        let conflicts = game.conflicts
        VStack(spacing: gap) {
            ForEach(0..<n, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<n, id: \.self) { col in
                        let index = row * n + col
                        let value = game.entries[index]
                        let given = game.isGiven(index)
                        let conflict = conflicts.contains(index)
                        Button { tap(index) } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(given ? Color.secondary.opacity(0.34) : Color.accentColor.opacity(0.22))
                                RoundedRectangle(cornerRadius: 5)
                                    .strokeBorder(conflict ? Color.orange : Color.accentColor.opacity(given ? 0.1 : 0.45), lineWidth: conflict ? 2 : 1)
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
                            .frame(width: cell, height: cell)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(given || game.completed)
                        .accessibilityLabel("Row \(row + 1), column \(col + 1)")
                        .accessibilityValue(symbol(value) + (given ? ", given" : "") + (conflict ? ", conflict" : ""))
                        .accessibilityIdentifier("tiny-cell-\(index)")
                    }
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(game.puzzle.kind == .takuzu ? "Two suns and two moons per line; no identical lines" : "Each row and column contains 1, 2, 3")
    }

    private func symbol(_ value: Int?) -> String {
        guard let value else { return "Empty" }
        return game.puzzle.kind == .takuzu ? (value == 1 ? "Sun" : "Moon") : String(value)
    }
}
