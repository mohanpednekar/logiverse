import PuzzleCore
import SwiftUI

/// Profile: totals at a glance and one tile per planet. A planet's full records and the
/// settings each open on their own page, so this screen stays a single screen.
struct ProfileView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let packs = PackCatalog.bundled.packs
        let packsDone = packs.filter { store.isComplete($0) }.count
        let summary = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        TabScreen {
            TabHeader(title: "Profile", subtitle: subtitle) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(Theme.panel, in: Circle())
                        .overlay(Circle().strokeBorder(Theme.panelStroke))
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("profile-settings")
            }

            summary {
                SummaryTile(title: "Solved", value: "\(store.totalSolved)", symbol: "checkmark.seal.fill", tint: .green)
                SummaryTile(title: "Day streak", value: "\(store.dailyStreak(today: today))", symbol: "flame.fill", tint: .orange)
                SummaryTile(title: "Packs", value: "\(packsDone)/\(packs.count)", symbol: "rosette",
                            tint: Color(red: 0.78, green: 0.70, blue: 1.0))
            }

            SectionTitle(text: "Planets")
            LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                ForEach(PuzzleKind.allCases) { kind in
                    // Opening a planet's records is navigation: no haptic.
                    NavigationLink {
                        KindStatsView(kind: kind)
                    } label: {
                        KindStatTile(kind: kind, stats: store.stats(for: kind))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("profile-kind-\(kind.rawValue)")
                }
            }
        }
    }

    private var subtitle: String {
        let solved = store.totalSolved
        return solved == 0 ? "Your journey across the cosmos starts here."
            : "\(solved) puzzle\(solved == 1 ? "" : "s") solved across the cosmos."
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .cosmicCard(tint, radius: 16, emphasis: 0.7)
        .accessibilityElement(children: .combine)
    }
}

private struct KindStatTile: View {
    let kind: PuzzleKind
    let stats: KindStats
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 30

    private var best: TimeInterval? { stats.bestTimes.values.min() }

    var body: some View {
        HStack(spacing: 10) {
            PlanetDot(kind: kind, size: dot)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.displayName)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(stats.solved == 0 ? "Not solved yet" : "\(stats.solved) solved\(best.map { " · best \($0.clockString)" } ?? "")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .cosmicCard(kind.color, radius: 16, emphasis: stats.solved > 0 ? 1 : 0.6)
    }
}

/// One planet's full records.
struct KindStatsView: View {
    let kind: PuzzleKind
    @Environment(ProgressStore.self) private var store

    var body: some View {
        let s = store.stats(for: kind)
        List {
            Section {
                HStack(spacing: 14) {
                    PlanetBadge(kind: kind, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.planetName).font(.headline).foregroundStyle(kind.color)
                        Text(kind.tagline).font(.footnote).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section("Progress") {
                LabeledContent("Solved", value: "\(s.solved) of \(s.started) started")
                LabeledContent("Average time", value: s.solved > 0 ? (s.totalTime / Double(s.solved)).clockString : "—")
            }
            Section("Best times") {
                ForEach(Difficulty.allCases) { d in
                    LabeledContent(d.displayName, value: s.bestTimes[d]?.clockString ?? "—")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { StarfieldBackground(accent: kind.color) }
        .navigationTitle(kind.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsView: View {
    @Environment(ProgressStore.self) private var store
    @State private var confirmReset = false

    var body: some View {
        @Bindable var store = store
        Form {
            Section("Gameplay") {
                Toggle("Highlight rule conflicts", isOn: $store.settings.highlightConflicts)
                Toggle("Highlight row, column & box", isOn: $store.settings.highlightPeers)
                Toggle("Haptic feedback", isOn: $store.settings.haptics)
                    // Turning haptics on gives a taste of them; turning them off stays silent.
                    .onChange(of: store.settings.haptics) { _, isOn in if isOn { Haptics.shared.play(.toggle) } }
            }
            Section {
                Button("Reset all progress", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Every puzzle in Logiverse is generated on your device and automatically verified to have exactly one solution.")
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.versionString)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { StarfieldBackground() }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Reset all statistics, streaks and saved games?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                Haptics.shared.play(.destructive)
                store.resetAll()
            }
        }
    }
}

extension Bundle {
    var versionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
