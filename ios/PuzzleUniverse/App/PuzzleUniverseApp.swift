import AVFoundation
import Combine
import PuzzleCore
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
            if CanonicalCloudRollout.isEnabled {
                // This dormant host never mounts the legacy writable navigation tree.
                CanonicalOnlineHost().environment(store)
            } else {
            RootView()
                .environment(store)
                .environment(purchases)
                .environment(dev)
                .task {
                    await purchases.loadOwnership()
                    if !store.walletReady { await store.settleLeague(today: DayKey(date: store.now())) }
                    store.setTokenPlan(purchases.hasPlus ? .infinity : .standard)
                    await purchases.recoverMockPhotons(in: store)
                    await purchases.loadItems()
                    await StoreRulesSource.refresh()
                }
                .onChange(of: purchases.updateCount) { _, _ in
                    Task { await purchases.recoverMockPhotons(in: store) }
                }
                .onChange(of: purchases.hasPlus) { _, _ in
                    if purchases.hasLoaded { store.setTokenPlan(purchases.hasPlus ? .infinity : .standard) }
                }
                .onChange(of: store.walletReady) { _, ready in
                    if ready && purchases.hasLoaded {
                        Task { await purchases.recoverMockPhotons(in: store) }
                    }
                }
                .onChange(of: store.saveGeneration) { _, _ in
                    if purchases.hasLoaded {
                        store.setTokenPlan(purchases.hasPlus ? .infinity : .standard)
                        Task {
                            if !store.walletReady { await store.settleLeague(today: DayKey(date: store.now())) }
                            await purchases.recoverMockPhotons(in: store)
                        }
                    }
                }
                .preferredColorScheme(.dark)
                // SharePlay can start a group solve from a call or a chat at any time.
                .task { GroupPlay.shared.listen() }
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
                .onAppear { MacWindow.keepUsable() }
                .onAppear { [store] in
                    GameCenter.shared.onSignIn = { store.reportToFriends() }
                    GameCenter.shared.authenticate()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard !CanonicalCloudRollout.isEnabled else { return }
            GameMusic.shared.setActive(phase == .active)
            if phase == .active { GameSounds.shared.becameActive() }
            else { GameSounds.shared.stopAll(); store.flush() }
        }
    }
}
