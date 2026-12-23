import AVFoundation
import PuzzleCore
import UIKit

/// The one device audio implementation; tests can record data without playing it.
@MainActor
protocol GameSoundPlaying: AnyObject {
    func play(_ data: Data)
    func stop()
}

@MainActor
private final class SystemGameSoundPlayer: GameSoundPlaying {
    private var active: AVAudioPlayer?

    func play(_ data: Data) {
        stop()
        do {
            // Ambient mixes with the player's other audio and respects the hardware Silent switch.
            let session = AVAudioSession.sharedInstance()
            if session.category != .ambient || session.mode != .default {
                try session.setCategory(.ambient, mode: .default, options: [])
            }
            let player = try AVAudioPlayer(data: data)
            player.prepareToPlay()
            active = player
            player.play()
        } catch {
            // Audio failure never affects gameplay or haptics.
            active = nil
        }
    }

    func stop() {
        active?.stop()
        active = nil
    }
}

/// One-shot sound dispatcher, independent of the hardware haptic gate and enable setting.
@MainActor
final class GameSounds {
    static let shared = GameSounds()
    var isEnabled: @MainActor () -> Bool
    private let isActive: @MainActor () -> Bool
    private let clock: @MainActor () -> TimeInterval
    private let player: any GameSoundPlaying
    private var gate = HapticGate()
    private var last: (event: HapticEvent, ends: TimeInterval)?
    private struct Key: Hashable { let event: HapticEvent; let theme: SoundTheme }
    private var cache: [Key: Data] = [:]
    private var interrupted = false

    init(player: (any GameSoundPlaying)? = nil,
         isEnabled: @escaping @MainActor () -> Bool = { false },
         isActive: @escaping @MainActor () -> Bool = { UIApplication.shared.applicationState == .active },
         clock: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.player = player ?? SystemGameSoundPlayer()
        self.isEnabled = isEnabled
        self.isActive = isActive
        self.clock = clock
    }

    /// An interruption end notification may be lost while suspended. Re-enable only future cues.
    func becameActive() { interrupted = false; stopAll() }

    func interruption(began: Bool) {
        interrupted = began
        if began { stopAll() }
    }

    func play(_ event: HapticEvent, theme: SoundTheme = .cosmic) {
        guard isEnabled(), isActive(), !interrupted else { stopAll(); return }
        let now = clock()
        // A one-shot's audible tail may be longer than its matching haptic.
        if let last, now < last.ends, event.spec.tier < last.event.spec.tier { return }
        guard gate.admit(event, at: now) else { return }
        if last != nil { player.stop() }
        let key = Key(event: event, theme: theme)
        let data: Data
        if let existing = cache[key] { data = existing }
        else {
            data = SoundEffects.wav(for: event, theme: theme)
            if cache.count >= 64 { cache.removeAll(keepingCapacity: true) }
            cache[key] = data
        }
        let duration = Double((data.count - 44) / 2) / Double(SoundEffects.sampleRate)
        last = (event, now + duration)
        player.play(data)
    }

    func stop(_ event: HapticEvent) {
        guard last?.event == event else { return }
        stopAll()
    }

    func stopAll() {
        if last != nil { player.stop() }
        last = nil
        gate = HapticGate()
    }

    func resetGate() { gate = HapticGate() }
}
