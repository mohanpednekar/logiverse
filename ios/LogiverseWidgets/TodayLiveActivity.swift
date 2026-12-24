import ActivityKit
import PuzzleCore
import SwiftUI
import WidgetKit

/// Today's puzzle in progress, on the Lock Screen and in the Dynamic Island.
struct TodayLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TodayActivityAttributes.self) { context in
            let state = context.state
            HStack(spacing: 14) {
                LevelBody(level: state.level, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.kind.displayName).font(.headline)
                    Text(progress(state)).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(time(state)).font(.title3.monospacedDigit().weight(.semibold))
                    Text(context.isStale ? "Yesterday" : status(state)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.07, green: 0.05, blue: 0.18))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(WidgetStyle.today)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { LevelBody(level: state.level, size: 36) }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(time(state)).font(.title3.monospacedDigit().weight(.semibold))
                }
                DynamicIslandExpandedRegion(.center) { Text(state.kind.displayName).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(context.isStale ? "Yesterday" : status(state)) · \(progress(state))").font(.subheadline).foregroundStyle(.secondary)
                }
            } compactLeading: {
                LevelBody(level: state.level, size: 22)
            } compactTrailing: {
                Text("\(state.solved)/\(DailyChallenge.setSize)").monospacedDigit().foregroundStyle(WidgetStyle.violet)
            } minimal: {
                LevelBody(level: state.level, size: 22)
            }
            .widgetURL(WidgetStyle.today)
        }
    }

    private func progress(_ state: TodayActivityAttributes.ContentState) -> String {
        "\(state.solved) of \(DailyChallenge.setSize) · \(state.streak)-day streak"
    }

    private func status(_ state: TodayActivityAttributes.ContentState) -> String {
        state.isSolved ? "Solved" : "Played"
    }

    private func time(_ state: TodayActivityAttributes.ContentState) -> String {
        String(format: "%d:%02d", state.seconds / 60, state.seconds % 60)
    }
}
