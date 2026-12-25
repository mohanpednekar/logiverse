import ActivityKit
import PuzzleCore
import SwiftUI

/// Starts, updates and ends the Live Activity for today's daily puzzle.
@MainActor
enum LiveToday {
    private static var running: [Activity<TodayActivityAttributes>] {
        Activity<TodayActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    /// - Parameter starts: whether to begin one when none is on. Only a puzzle whose clock has
    ///   started gets one, and iOS only lets an app in the foreground begin it.
    static func show(_ state: TodayActivityAttributes.ContentState, day: DayKey, starts: Bool) {
        let content = ActivityContent(state: state, staleDate: day.offset(by: 1).date())
        if let activity = running.first(where: { $0.attributes.day == day }) {
            Task {
                if state.isSolved {
                    await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60)))
                } else {
                    await activity.update(content)
                }
            }
        } else if starts, !state.isSolved, ActivityAuthorizationInfo().areActivitiesEnabled {
            let others = Activity<TodayActivityAttributes>.activities
            Task { for other in others { await other.end(nil, dismissalPolicy: .immediate) } }
            _ = try? Activity.request(attributes: TodayActivityAttributes(day: day), content: content)
        }
    }

    /// Takes down an activity left from an earlier day.
    static func endOld(before day: DayKey) {
        let old = Activity<TodayActivityAttributes>.activities.filter { $0.attributes.day < day }
        Task { for activity in old { await activity.end(nil, dismissalPolicy: .immediate) } }
    }
}

/// Follows a game, and tells the Live Activity about it when it is today's daily puzzle.
private struct LiveTodayTracker: ViewModifier {
    let model: GameModel
    @Environment(ProgressStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: model.clockRunning) { tell() }
            .onChange(of: model.isPaused) { tell() }
            .onChange(of: model.session?.completed) { tell() }
            .onChange(of: scenePhase) { tell() }
            .onDisappear { tell(starts: false) }
    }

    private func tell(starts: Bool = true) {
        guard let session = model.session, let day = session.dailyDay, day == store.currentGameDay else { return }
        let level = session.puzzle.difficulty
        let state = TodayActivityAttributes.ContentState(
            kind: session.puzzle.kind, level: level, seconds: Int(model.shownElapsed), isSolved: session.completed,
            solved: store.dailySolvedCount(day, tiers: [level]), streak: store.dailyStreak(today: day))
        LiveToday.show(state, day: day, starts: starts && model.clockRunning && scenePhase == .active)
    }
}

extension View {
    func tracksLiveToday(_ model: GameModel) -> some View { modifier(LiveTodayTracker(model: model)) }
}
