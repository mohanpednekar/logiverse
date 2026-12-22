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
                .onAppear { dev.attach(store: store, purchases: purchases) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.flush() }
        }
    }
}
