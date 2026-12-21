import PuzzleCore
import SwiftUI

struct HomeView: View {
    @Environment(ProgressStore.self) private var store
    @State private var path: [GameRoute] = []
    @State private var choosingKind: PuzzleKind?
    @State private var choosingPack: PuzzlePack?
    @State private var showStats = false
    @State private var showSettings = false
    @State private var today = DayKey(date: .now)
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if let last = store.lastSession {
                        ContinueCard(session: last) { open(.resume(last.puzzle.id)) }
                    }
                    DailySection(today: today) { kind in open(.daily(kind, today)) }
                    PacksSection { choosingPack = $0 }
                    exploreSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background { StarfieldBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showStats = true } label: { Image(systemName: "chart.bar.xaxis") }
                        .accessibilityLabel("Statistics")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: GameRoute.self) { route in
                GameView(route: route, store: store) { next in
                    // "Next puzzle" from the completion screen replaces the current game.
                    path.removeLast()
                    if let next { path.append(next) }
                }
            }
            .sheet(item: $choosingKind) { kind in
                NewGameSheet(kind: kind) { difficulty in
                    choosingKind = nil
                    open(.new(kind, difficulty))
                }
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
            }
            .sheet(item: $choosingPack) { pack in
                PackSheet(pack: pack) { level in
                    choosingPack = nil
                    open(.pack(level.ref))
                }
                .presentationDetents([.large])
                .presentationBackground(.ultraThinMaterial)
            }
            .sheet(isPresented: $showStats) { StatsView(today: today) }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { today = DayKey(date: .now) }
        }
    }


    /// Starts a game. Every way into a puzzle feels the same.
    private func open(_ route: GameRoute) {
        Haptics.shared.play(.confirm)
        path.append(route)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Puzzle Universe")
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(
                    LinearGradient(colors: [.white, Color(red: 0.78, green: 0.70, blue: 1.0)], startPoint: .leading, endPoint: .trailing)
                )
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.top, 8)
    }

    private var subtitle: String {
        let solved = store.totalSolved
        return solved == 0 ? "Infinite logic worlds, every one provably solvable." : "\(solved) puzzle\(solved == 1 ? "" : "s") solved across the cosmos."
    }

    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Explore")
                .font(.title2.bold())
            let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: sizeClass == .regular ? 3 : 2)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(PuzzleKind.allCases) { kind in
                    PlanetCard(kind: kind, stats: store.stats(for: kind)) { choosingKind = kind }
                }
            }
        }
    }
}

private struct ContinueCard: View {
    let session: GameSession
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Panel(tint: session.puzzle.kind.color) {
                HStack(spacing: 14) {
                    PlanetBadge(kind: session.puzzle.kind, size: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Continue")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.6))
                        Text("\(session.puzzle.kind.displayName) · \(session.puzzle.difficulty.displayName)")
                            .font(.headline)
                        ProgressView(value: session.progress)
                            .tint(session.puzzle.kind.color)
                    }
                    Spacer()
                    Text(session.elapsed.clockString)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                    Image(systemName: "play.fill")
                        .foregroundStyle(session.puzzle.kind.color)
                }
            }
        }
        .buttonStyle(PressableStyle())
    }
}

private struct DailySection: View {
    @Environment(ProgressStore.self) private var store
    let today: DayKey
    let open: (PuzzleKind) -> Void

    var body: some View {
        let done = store.dailyCompleted(today)
        let difficulty = DailyChallenge.difficulty(for: today)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily Challenge")
                    .font(.title2.bold())
                DifficultyStars(difficulty: difficulty)
                Spacer()
                let streak = store.dailyStreak(today: today)
                if streak > 0 {
                    Label("\(streak)", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                        .accessibilityLabel("\(streak) day streak")
                }
            }
            Text(today.date().formatted(date: .complete, time: .omitted))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(PuzzleKind.allCases) { kind in
                        Button { open(kind) } label: {
                            VStack(spacing: 10) {
                                PlanetBadge(kind: kind, size: 44)
                                Text(kind.displayName)
                                    .font(.subheadline.weight(.semibold))
                                Image(systemName: done.contains(kind) ? "checkmark.seal.fill" : "circle.dashed")
                                    .foregroundStyle(done.contains(kind) ? .green : .white.opacity(0.4))
                            }
                            .frame(width: 112)
                            .padding(.vertical, 16)
                            .background(kind.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(kind.color.opacity(0.35)))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Daily \(kind.displayName)\(done.contains(kind) ? ", completed" : "")")
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            Text("\(done.count) of \(PuzzleKind.allCases.count) complete today")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

private struct PlanetCard: View {
    let kind: PuzzleKind
    let stats: KindStats
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                PlanetBadge(kind: kind, size: 52)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                Text(kind.displayName)
                    .font(.headline)
                Text(kind.planetName)
                    .font(.caption)
                    .foregroundStyle(kind.color)
                Text(kind.tagline)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(3, reservesSpace: true)
                if stats.solved > 0 {
                    Label("\(stats.solved) solved", systemImage: "checkmark")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [kind.color.opacity(0.22), kind.color.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(kind.color.opacity(0.35)))
        }
        .buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
