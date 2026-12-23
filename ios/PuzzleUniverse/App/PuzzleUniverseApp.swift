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
            RootView()
                .environment(store)
                .environment(purchases)
                .environment(dev)
                .task {
                    await purchases.load()
                    if !store.walletReady { await store.settleLeague(today: DayKey(date: store.now())) }
                    store.setTokenPlan(purchases.hasPlus ? .infinity : .standard)
                    await purchases.recoverMockPhotons(in: store)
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
                .tint(Color(red: 0.69, green: 0.58, blue: 1.0))
                .onAppear { [store] in Haptics.shared.isEnabled = { store.settings.haptics } }
                .onAppear { [store] in GameSounds.shared.isEnabled = { store.settings.sounds } }
                .onChange(of: store.settings.sounds) { _, enabled in
                    if !enabled { GameSounds.shared.stopAll() }
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { note in
                    guard let number = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                          let type = AVAudioSession.InterruptionType(rawValue: number) else { return }
                    GameSounds.shared.interruption(began: type == .began)
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main)) { note in
                    guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                          AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
                    GameSounds.shared.stopAll()
                }
                .onAppear { dev.attach(store: store, purchases: purchases) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { GameSounds.shared.becameActive() }
            else { GameSounds.shared.stopAll(); store.flush() }
        }
    }
}
