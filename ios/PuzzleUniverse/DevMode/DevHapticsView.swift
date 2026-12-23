import PuzzleCore
import SwiftUI

/// Dev mode's list of every haptic in the game, to feel each one on a real iPhone without
/// earning it. Celebrations come first, from the most everyday to the rarest.
struct DevHapticsView: View {
    /// Bumped to start the meteor shower over with its haptic.
    @State private var shower = 0

    var body: some View {
        List {
            Section {
                ForEach(HapticEvent.celebrationOrder, id: \.self) { row($0) }
            } header: { Text("Celebrations") } footer: {
                Text("Haptic feedback has to be on in Settings. With Reduce Motion on, each celebration is a single success tap. To feel the flights with their pictures, replay them from the dev panel.")
            }
            section("Signals", .signal)
            section("Moves", .feedback)
            section("Touches", .ambient)
        }
        .navigationTitle("Haptics")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if shower > 0 { MeteorShowerView().id(shower) }
        }
    }

    private func section(_ title: String, _ tier: HapticTier) -> some View {
        Section(title) {
            ForEach(HapticEvent.allCases.filter { $0.spec.tier == tier }, id: \.self) { row($0) }
        }
    }

    private func row(_ event: HapticEvent) -> some View {
        Button {
            shower = event == .meteorShower ? shower + 1 : 0
            Haptics.shared.replay(event)
        } label: {
            LabeledContent(Self.name(event), value: event.rawValue)
        }
    }

    private static func name(_ event: HapticEvent) -> String {
        switch event {
        case .solved: "Puzzle solved"
        case .personalBest: "New best time"
        case .streakExtended: "Star for the streak"
        case .unlock: "Level, system or achievement"
        case .promoted: "League promotion"
        case .tierReward: DailyRewards.tierReward
        case .packFinished: "Pack or planet finished"
        case .milestone: "Streak milestone"
        case .meteorShower: "Meteor shower"
        case .fullClear: DailyRewards.fullClearReward
        case .tierRewardGroup: DailyRewards.tierRewardGroup
        case .fullClearGroup: DailyRewards.fullClearGroup
        case .launch: "Flight"
        case .gather: "Every level cleared"
        case .arrive: "Landing"
        case .promotedGrand: "Promotion to a top league"
        case .arriveGrand: "Landing on a top level"
        case .voyage: "First flight to a level or league"
        default: event.rawValue.prefix(1).uppercased() + String(event.rawValue.dropFirst())
        }
    }
}
