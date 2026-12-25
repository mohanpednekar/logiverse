import PuzzleCore
import SwiftUI
import WidgetKit

extension WidgetSnapshot {
    @MainActor
    init(_ store: ProgressStore) {
        let day = store.currentGameDay
        let level = store.currentDailyTier(day)
        let streak = store.streak(today: day)
        let precleared = store.dailyPreclearedTiers(day)
        self.init(day: day, playerSeed: store.playerSeed, level: level,
                  solved: store.dailyCompleted(day, tier: level), streak: streak.current,
                  freezes: streak.freezes, dayDone: streak.todayDone,
                  newDayLevel: DailyChallenge.tiers.first { !precleared.contains($0) } ?? DailyChallenge.tiers[0])
    }
}

/// Keeps the widgets showing what the save says, and opens Today when one is tapped.
struct WidgetSync: ViewModifier {
    @Binding var tab: AppTab
    @Environment(ProgressStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: WidgetSnapshot(store), initial: true) { _, snapshot in publish(snapshot) }
            // A new day changes the snapshot without changing the save.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    LiveToday.endOld(before: store.currentGameDay)
                    publish(WidgetSnapshot(store))
                }
            }
            // Navigation: no haptic.
            .onOpenURL { url in
                if url.scheme == "logiverse", url.host == "today" { tab = .today }
            }
    }

    private func publish(_ snapshot: WidgetSnapshot) {
        if snapshot != WidgetShare.read(), WidgetShare.write(snapshot) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
