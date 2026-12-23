import PuzzleCore
import SwiftUI

/// Today: pick up where you left off, and today's daily ladder (`DailyLadder`): five Lunar
/// puzzles picked at random for the player; finishing them opens five Solar, then Stellar, then
/// Galactic and Cosmic (those two in Plus).
struct TodayView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play

    var body: some View {
        let summary = store.streak(today: today)
        let streak = summary.current
        TabScreen {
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

            if let last = store.lastSession {
                ContinueCard(session: last) { play(.resume(last.puzzle.id)) }
            }

            VStack(alignment: .leading, spacing: 8) {
                // Side by side where they fit, with the button's words on two lines on a narrow
                // phone; at large text sizes, one above the other.
                ViewThatFits(in: .horizontal) {
                    titleRow { archiveLink(lines: 1) }
                    titleRow { archiveLink(lines: 2) }
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(text: "Daily Challenge")
                        archiveLink(lines: 1).minimumScaleFactor(0.7)
                    }
                }
                DailyLadder(day: today)
            }
        }
    }

    private func titleRow(_ link: () -> some View) -> some View {
        HStack(spacing: 12) {
            SectionTitle(text: "Daily Challenge").lineLimit(1).fixedSize()
            Spacer(minLength: 0)
            link().fixedSize()
        }
    }

    /// The calendar button: every past daily. Opening it is navigation: no haptic.
    private func archiveLink(lines: Int) -> some View {
        NavigationLink {
            ArchiveView(today: today)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text(lines == 1 ? "Past Daily Challenges" : "Past Daily\nChallenges")
                    .font(lines == 1 ? .footnote.weight(.semibold) : .caption.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(lines)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(minHeight: 36)
            .background(Theme.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.panelStroke))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Past Daily Challenges")
        .accessibilityIdentifier("today-archive")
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

private struct ContinueCard: View {
    let session: GameSession
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Panel(tint: session.puzzle.kind.color) {
                HStack(spacing: 12) {
                    PlanetDot(kind: session.puzzle.kind, size: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Continue")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.6))
                        Text("\(session.puzzle.kind.displayName) · \(session.puzzle.difficulty.displayName)")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        ProgressView(value: session.progress)
                            .tint(session.puzzle.kind.color)
                    }
                    Spacer(minLength: 0)
                    Text(session.elapsed.clockString)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                    Image(systemName: "play.fill")
                        .foregroundStyle(session.puzzle.kind.color)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Continue \(session.puzzle.kind.displayName), \(session.puzzle.difficulty.displayName), \(session.elapsed.clockString)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("today-continue")
    }
}
