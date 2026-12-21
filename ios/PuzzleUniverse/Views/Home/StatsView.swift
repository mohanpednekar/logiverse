import PuzzleCore
import SwiftUI

struct StatsView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Puzzles solved", value: "\(store.totalSolved)")
                    LabeledContent("Daily streak") {
                        Label("\(store.dailyStreak(today: today))", systemImage: "flame.fill")
                            .foregroundStyle(.orange)
                    }
                    let packs = PackCatalog.bundled.packs
                    LabeledContent("Packs complete", value: "\(packs.filter { store.isComplete($0) }.count) of \(packs.count)")
                }
                ForEach(PuzzleKind.allCases) { kind in
                    let s = store.stats(for: kind)
                    Section {
                        LabeledContent("Solved", value: "\(s.solved) of \(s.started) started")
                        if s.solved > 0 {
                            LabeledContent("Average time", value: (s.totalTime / Double(s.solved)).clockString)
                        }
                        ForEach(Difficulty.allCases) { d in
                            LabeledContent("Best · \(d.displayName)", value: s.bestTimes[d]?.clockString ?? "—")
                        }
                    } header: {
                        Label(kind.displayName, systemImage: kind.symbol)
                            .foregroundStyle(kind.color)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { StarfieldBackground() }
            .navigationTitle("Statistics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct SettingsView: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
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
                    Text("Every puzzle in Puzzle Universe is generated on your device and automatically verified to have exactly one solution.")
                }
                Section("About") {
                    LabeledContent("Version", value: Bundle.main.versionString)
                }
            }
            .scrollContentBackground(.hidden)
            .background { StarfieldBackground() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Reset all statistics, streaks and saved games?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    Haptics.shared.play(.destructive)
                    store.resetAll()
                }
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
