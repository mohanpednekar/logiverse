import PuzzleCore
import SwiftUI

/// Today's daily ladder (`DailyLadder`): five Lunar puzzles picked at random for the player;
/// finishing them opens five Solar, then Stellar, then Galactic and Cosmic (those two in Plus).
/// The last unfinished game waits in a bar above the tab bar, in reach however far the page
/// is scrolled.
struct TodayView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play

    var body: some View {
        let summary = store.streak(today: today)
        let streak = summary.current
        TabScreen(bar: store.lastSession.map { last in
            ContinueBar(session: last) { play(.resume(last.puzzle.id)) }
        }) {
            TabHeader(title: "Logiverse", subtitle: today.date().formatted(date: .complete, time: .omitted)) {
                if streak > 0 {
                    Label("\(streak)", systemImage: "flame.fill")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.orange.opacity(0.15), in: Capsule())
                        .overlay(Capsule().strokeBorder(.orange.opacity(0.4)))
                        .accessibilityLabel("\(streak) day streak")
                }
                if summary.freezes > 0 {
                    Label("\(summary.freezes)", systemImage: "snowflake")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(.cyan.opacity(0.15), in: Capsule())
                        .accessibilityLabel("\(summary.freezes) streak freeze\(summary.freezes == 1 ? "" : "s")")
                }
            }

            if let missed = repairDay(summary) {
                NavigationLink {
                    ArchiveDayView(day: missed, today: today)
                } label: {
                    RepairCard(day: missed, today: today, window: purchases.rules.streak.repairWindowDays)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("today-repair")
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Daily Challenge")
                DailyLadder(day: today)
            }
        }
    }

    /// The newest missed day that can still mend the streak: after the first day the player
    /// ever solved, and on or after launch.
    private func repairDay(_ summary: StreakSummary) -> DayKey? {
        guard let first = summary.stars.first else { return nil }
        return summary.repairable.first { $0 > first && $0 >= purchases.rules.launchDay }
    }
}

private struct RepairCard: View {
    let day: DayKey
    let today: DayKey
    let window: Int

    var body: some View {
        let lastChance = day.offset(by: window - 1)
        let daysLeft = today.days(to: lastChance)
        HStack(spacing: 12) {
            Image(systemName: "bandage.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Mend your streak")
                    .font(.subheadline.weight(.semibold))
                Text("You missed \(day.date().formatted(.dateTime.weekday(.wide))). Clear five of its puzzles \(daysLeft == 0 ? "today" : "within \(daysLeft + 1) days") to count it.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .cosmicCard(.orange, radius: 14)
    }
}

/// The game to go back to, in one short row.
private struct ContinueBar: View {
    let session: GameSession
    let action: () -> Void

    private var name: String { session.puzzle.kind.displayName }
    private var level: String { session.puzzle.difficulty.displayName }

    var body: some View {
        let color = session.puzzle.kind.color
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 12) {
                PlanetDot(kind: session.puzzle.kind, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Continue")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(name) · \(level)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    ProgressView(value: session.progress)
                        .tint(color)
                }
                Text(session.elapsed.clockString)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.75))
                Image(systemName: "play.fill")
                    .foregroundStyle(color)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            // Puzzles scroll behind it, so it's more solid than a card on the page.
            .background(color.opacity(0.14), in: shape)
            .background(Theme.space.opacity(0.75), in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Theme.panelStroke))
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        // Past this size it would cover the page: touching and holding it shows it large instead,
        // as in the tab bar.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityShowsLargeContentViewer { Label("Continue \(name), \(level)", systemImage: "play.fill") }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Continue \(name), \(level), \(session.elapsed.clockString)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("today-continue")
    }
}
