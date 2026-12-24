import Foundation
import PuzzleCore
import WatchKit

/// One watchOS adapter to the shared semantic vocabulary. The Watch has only its own fixed
/// haptics, so each event takes the one whose documented meaning fits (see HAPTICS.md). There is
/// no default case: a new event has to choose.
final class WatchHaptics {
    private var gate = HapticGate()

    func play(_ event: HapticEvent) {
        guard gate.admit(event, at: ProcessInfo.processInfo.systemUptime) else { return }
        WKInterfaceDevice.current().play(Self.kind(for: event))
    }

    private static func kind(for event: HapticEvent) -> WKHapticType {
        switch event {
        // Something finished well. The Watch can't scale a celebration, so all share this.
        case .solved, .streakExtended, .personalBest, .unlock, .packFinished, .milestone, .meteorShower,
             .tierReward, .fullClear, .tierRewardGroup, .fullClearGroup, .checkClean, .reward: .success
        // A step up, short of finishing.
        case .lineComplete, .promoted, .promotedGrand: .directionUp
        case .relegated: .directionDown
        // Not right, and easy to put right.
        case .conflict: .retry
        case .mistakesRemoved, .stuck: .failure
        case .confirm, .countdownGo, .launch, .gather, .voyage: .start
        case .destructive: .stop
        case .select, .place, .clear, .mark, .paint, .undo, .hint, .toggle, .move,
             .countdownTick, .clockTick, .arrive, .arriveGrand: .click
        }
    }
}
