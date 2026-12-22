import SwiftUI

@main
struct PuzzleUniverseApp: App {
    @State private var store = ProgressStore()
    @State private var purchases = Purchases.live()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(purchases)
                .task { await purchases.load() }
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.69, green: 0.58, blue: 1.0))
                .onAppear { [store] in Haptics.shared.isEnabled = { store.settings.haptics } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.flush() }
        }
    }
}
