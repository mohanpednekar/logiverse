import PuzzleCore
import UIKit

/// Plays a vibration. The app has exactly one real implementation (`SystemHapticPlayer`);
/// tests swap in a recorder.
@MainActor
protocol HapticPlaying: AnyObject {
    /// Warms up the hardware so the first tap of a game isn't late.
    func prepare()
    func play(_ event: HapticEvent, pattern: HapticPattern)
}

/// The one door to haptics in the app. Call `play(_:)` with a semantic event from the
/// vocabulary in PuzzleCore (`HapticEvent`, documented in HAPTICS.md); never call UIKit or
/// Core Haptics directly. This service applies the player's setting, Reduce Motion, and the
/// repeat and priority rules, so every screen feels the same.
@MainActor
final class Haptics {
    static let shared = Haptics()

    /// The player's "Haptic feedback" setting. The app wires this to `ProgressStore`.
    var isEnabled: @MainActor () -> Bool
    private let reduceMotion: @MainActor () -> Bool
    private let clock: @MainActor () -> TimeInterval
    private let player: any HapticPlaying
    private var gate = HapticGate()

    init(player: (any HapticPlaying)? = nil,
         isEnabled: @escaping @MainActor () -> Bool = { true },
         reduceMotion: @escaping @MainActor () -> Bool = { UIAccessibility.isReduceMotionEnabled },
         clock: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.player = player ?? SystemHapticPlayer()
        self.isEnabled = isEnabled
        self.reduceMotion = reduceMotion
        self.clock = clock
    }

    func prepare() {
        guard isEnabled() else { return }
        player.prepare()
    }

    func play(_ event: HapticEvent) {
        guard isEnabled(), gate.admit(event, at: clock()) else { return }
        let spec = event.spec
        player.play(event, pattern: reduceMotion() ? spec.reducedPattern : spec.pattern)
    }

    /// For actions that produce several events at once: plays only the most significant.
    func play(strongestOf events: [HapticEvent]) {
        if let event = HapticEvent.strongest(events) { play(event) }
    }
}
