import PuzzleCore
import SwiftUI

/// Today: pick up where you left off, and today's daily set (10 puzzle types picked at random
/// for the date, the same for everyone) in one compact grid.
struct TodayView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let kinds = DailyChallenge.kinds(on: today)
        let done = store.dailyCompleted(today).intersection(kinds)
        let summary = store.streak(today: today)
        let streak = summary.current
        let total = kinds.count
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

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    SectionTitle(text: "Daily Challenge")
                    DifficultyBadge(difficulty: DailyChallenge.difficulty(for: today))
                    Spacer(minLength: 0)
                    Text("\(done.count)/\(total)")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .accessibilityLabel("\(done.count) of \(total) complete today")
                }
                ProgressView(value: Double(done.count), total: Double(total))
                    .tint(Color(red: 0.69, green: 0.58, blue: 1.0))
                    .accessibilityHidden(true)
                LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                    ForEach(kinds) { kind in
                        DailyTile(kind: kind, done: done.contains(kind)) { play(.daily(kind, today)) }
                    }
                }
                .padding(.top, 4)
            }

            // Opening the archive is navigation: no haptic.
            NavigationLink {
                ArchiveView(today: today)
            } label: {
                HStack {
                    Label("Past dailies", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(purchases.hasPlus ? "Since launch" : "Last \(purchases.rules.freeArchiveDays) days free")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("today-archive")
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
                Text("You missed \(day.date().formatted(.dateTime.weekday(.wide))). Solve one of its dailies \(daysLeft == 0 ? "today" : "within \(daysLeft + 1) days") to count it.")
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

struct DailyTile: View {
    let kind: PuzzleKind
    let done: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var dot: CGFloat = 30

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PlanetDot(kind: kind, size: dot)
                    .overlay(alignment: .bottomTrailing) {
                        if done {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.weight(.bold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .green)
                                .offset(x: 4, y: 4)
                        }
                    }
                Text(kind.displayName)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .cosmicCard(kind.color, radius: 16, emphasis: done ? 0.55 : 1)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Daily \(kind.displayName)\(done ? ", completed" : "")")
        .accessibilityIdentifier("daily-\(kind.rawValue)")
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
