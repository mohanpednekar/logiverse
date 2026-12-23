import CoreHaptics
import PuzzleCore
import UIKit

/// Turns `HapticPattern`s into real vibrations. The system primitives use UIKit's feedback
/// generators, which feel native and follow the System Haptics setting. Custom patterns use
/// Core Haptics and fall back to their primitive where the hardware can't play them (most
/// iPads have no haptic engine; there everything quietly does nothing).
///
/// This is the only file in the app allowed to touch UIKit or Core Haptics feedback APIs.
@MainActor
final class SystemHapticPlayer: HapticPlaying {
    private let supportsCustomPatterns: Bool
    private var engine: CHHapticEngine?
    /// The custom pattern started last, kept so `stop` can cut it short.
    private var custom: (any CHHapticPatternPlayer)?
    private let selection: UISelectionFeedbackGenerator
    private let notification: UINotificationFeedbackGenerator
    private var impacts: [HapticImpact: UIImpactFeedbackGenerator] = [:]

    init() {
        supportsCustomPatterns = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        selection = UISelectionFeedbackGenerator()
        notification = UINotificationFeedbackGenerator()
    }

    func prepare() {
        selection.prepare()
        impact(.rigid).prepare()
        _ = runningEngine()
    }

    func play(_ event: HapticEvent, pattern: HapticPattern) {
        switch pattern {
        case .selection:
            selection.selectionChanged()
            selection.prepare()
        case .impact(let weight, let intensity):
            let generator = impact(weight)
            generator.impactOccurred(intensity: CGFloat(intensity))
            generator.prepare()
        case .notification(let kind):
            notification.notificationOccurred(kind.feedbackType)
            notification.prepare()
        case .custom(let pulses, let fallback):
            if !playCustom(pulses) { play(event, pattern: fallback) }
        }
    }

    func stop() {
        try? custom?.stop(atTime: CHHapticTimeImmediate)
        custom = nil
    }

    private func impact(_ weight: HapticImpact) -> UIImpactFeedbackGenerator {
        if let generator = impacts[weight] { return generator }
        let generator = UIImpactFeedbackGenerator(style: weight.feedbackStyle)
        impacts[weight] = generator
        return generator
    }

    private func playCustom(_ pulses: [HapticPulse]) -> Bool {
        guard let engine = runningEngine() else { return false }
        do {
            let events = pulses.map { pulse in
                let parameters = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(pulse.intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(pulse.sharpness)),
                ]
                return pulse.duration > 0
                    ? CHHapticEvent(eventType: .hapticContinuous, parameters: parameters,
                                    relativeTime: pulse.time, duration: pulse.duration)
                    : CHHapticEvent(eventType: .hapticTransient, parameters: parameters, relativeTime: pulse.time)
            }
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
            custom = player
            return true
        } catch {
            self.engine = nil
            return false
        }
    }

    /// The engine shuts itself down when idle and after interruptions, so start it before
    /// every custom pattern; starting a running engine is cheap.
    private func runningEngine() -> CHHapticEngine? {
        guard supportsCustomPatterns else { return nil }
        if engine == nil {
            guard let created = try? CHHapticEngine() else { return nil }
            created.playsHapticsOnly = true
            created.isAutoShutdownEnabled = true
            engine = created
        }
        do {
            try engine?.start()
            return engine
        } catch {
            engine = nil
            return nil
        }
    }
}

private extension HapticImpact {
    var feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle {
        switch self {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        case .soft: .soft
        case .rigid: .rigid
        }
    }
}

private extension HapticNotification {
    var feedbackType: UINotificationFeedbackGenerator.FeedbackType {
        switch self {
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }
}
