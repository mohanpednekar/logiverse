import AVFoundation
import Combine
import SwiftUI

@main
struct PuzzleUniverseApp: App {
    @State private var store = ProgressStore()
    @State private var purchases = Purchases.live()
    /// Dev mode (internal TestFlight builds only); inert everywhere else.
    @State private var dev = DevModeController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(purchases)
                .environment(dev)
                .task { await purchases.load() }
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.69, green: 0.58, blue: 1.0))
                .onAppear { [store] in Haptics.shared.isEnabled = { store.settings.haptics } }
                .onAppear { [store] in GameSounds.shared.isEnabled = { store.settings.sounds } }
                .onChange(of: store.settings.sounds) { _, enabled in
                    if !enabled { GameSounds.shared.stopAll() }
                }
                .onAppear {
                    GameMusic.shared.preferences(enabled: store.settings.music, volume: store.settings.ambientVolume)
                    GameMusic.shared.setActive(scenePhase == .active)
                }
                .onChange(of: store.settings.music) { _, _ in
                    GameMusic.shared.preferences(enabled: store.settings.music, volume: store.settings.ambientVolume)
                }
                .onChange(of: store.settings.ambientVolume) { _, _ in
                    GameMusic.shared.preferences(enabled: store.settings.music, volume: store.settings.ambientVolume)
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { note in
                    guard let number = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                          let type = AVAudioSession.InterruptionType(rawValue: number) else { return }
                    GameSounds.shared.interruption(began: type == .began)
                    let rawOptions = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    GameMusic.shared.interruption(began: type == .began,
                        shouldResume: AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume))
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main)) { note in
                    guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                          let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
                    if reason == .oldDeviceUnavailable {
                        GameSounds.shared.stopAll()
                        GameMusic.shared.routeLost()
                    } else if reason == .newDeviceAvailable {
                        GameMusic.shared.routeConnected()
                    }
                }
                .onAppear { dev.attach(store: store, purchases: purchases) }
        }
        .onChange(of: scenePhase) { _, phase in
            GameMusic.shared.setActive(phase == .active)
            if phase == .active { GameSounds.shared.becameActive() }
            else { GameSounds.shared.stopAll(); store.flush() }
        }
    }
}
