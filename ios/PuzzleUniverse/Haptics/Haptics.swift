import PuzzleCore
import UIKit

/// Plays a vibration. The app has exactly one real implementation (`SystemHapticPlayer`);
/// tests swap in a recorder.
@MainActor
protocol HapticPlaying: AnyObject {
    /// Warms up the hardware so the first tap of a game isn't late.
    func prepare()
    func play(_ event: HapticEvent, pattern: HapticPattern)
    /// Cuts short the custom pattern still playing, if any.
    func stop()
}

/// The one door to haptics in the app. Call `play(_:)` with a semantic event from the
/// vocabulary in PuzzleCore (`HapticEvent`, documented in HAPTICS.md); never call UIKit or
/// Core Haptics directly. This service applies the player's setting, Reduce Motion, and the
/// repeat and priority rules, so every screen feels the same.
@MainActor
final class Haptics {
    static let shared = Haptics(sound: GameSounds.shared)

    /// The player's "Haptic feedback" setting. The app wires this to `ProgressStore`.
    var isEnabled: @MainActor () -> Bool
    private let reduceMotion: @MainActor () -> Bool
    private let clock: @MainActor () -> TimeInterval
    private let player: any HapticPlaying
    private let sound: GameSounds?
    private var gate = HapticGate()
    /// The last event played, and when its pattern ends.
    private var last: (event: HapticEvent, ends: TimeInterval)?

    init(player: (any HapticPlaying)? = nil,
         isEnabled: @escaping @MainActor () -> Bool = { true },
         reduceMotion: @escaping @MainActor () -> Bool = { UIAccessibility.isReduceMotionEnabled },
         sound: GameSounds? = nil,
         clock: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.player = player ?? SystemHapticPlayer()
        self.sound = sound
        self.isEnabled = isEnabled
        self.reduceMotion = reduceMotion
        self.clock = clock
    }

    func prepare() {
        guard isEnabled() else { return }
        player.prepare()
    }

    func play(_ event: HapticEvent, soundTheme: SoundTheme = .cosmic, playsSound: Bool = true,
              grandeur: FlightGrandeur? = nil, timeScale: Double = 1) {
        if playsSound { sound?.play(event, theme: soundTheme) }
        let now = clock()
        let spec = event.spec
        let reduced = reduceMotion()
        let pattern = reduced ? spec.reducedPattern : grandeur.map { spec.pattern.scaled(for: $0, timeScale: timeScale) } ?? spec.pattern
        let gateSpec = grandeur == nil || reduced ? spec : HapticSpec(tier: spec.tier, pattern: pattern,
            reducedPattern: spec.reducedPattern, minimumInterval: spec.minimumInterval,
            hold: spec.tier == .celebration ? max(spec.hold, pattern.duration + 0.1) : spec.hold)
        guard isEnabled(), gate.admit(event, at: now, spec: gateSpec) else { return }
        // Whatever the gate lets through replaces a pattern still playing, never overlaps it.
        if let last, now < last.ends { player.stop() }
        last = (event, now + pattern.duration)
        player.play(event, pattern: pattern)
    }

    /// Ends `event` early because what it celebrates left the screen (a completion screen closed,
    /// a flight skipped), and lets the next haptic play at once. Does nothing if something else
    /// has played since.
    func stop(_ event: HapticEvent) {
        sound?.stop(event)
        guard let last, last.event == event else { return }
        if clock() < last.ends { player.stop() }
        self.last = nil
        gate.release()
    }

    /// Plays an event again whatever came before it. Only for dev mode's list of haptics.
    func replay(_ event: HapticEvent) {
        gate = HapticGate()
        sound?.resetGate()
        play(event)
    }

    /// For actions that produce several events at once: plays only the most significant.
    func play(strongestOf events: [HapticEvent], soundTheme: SoundTheme = .cosmic) {
        if let event = HapticEvent.strongest(events) { play(event, soundTheme: soundTheme) }
    }
}
