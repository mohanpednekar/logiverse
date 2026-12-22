import Foundation
import PuzzleCore
import WatchKit

/// One watchOS adapter to the shared semantic vocabulary. System primitives on the wrist.
final class WatchHaptics {
    private var gate = HapticGate()
    func play(_ event: HapticEvent) {
        guard gate.admit(event, at: ProcessInfo.processInfo.systemUptime) else { return }
        let kind: WKHapticType
        switch event {
        case .solved, .lineComplete, .checkClean, .streakExtended, .personalBest, .unlock, .reward: kind = .success
        case .conflict, .mistakesRemoved, .stuck: kind = .failure
        case .confirm: kind = .start
        case .destructive: kind = .stop
        default: kind = .click
        }
        WKInterfaceDevice.current().play(kind)
    }
}
