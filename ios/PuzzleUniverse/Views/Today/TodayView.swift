import PuzzleCore
import SwiftUI

/// Today: pick up where you left off, and today's daily ladder: five Lunar puzzles picked at
/// random for the date (the same for everyone); finishing them opens five Solar, then Stellar,
/// then Galactic and Cosmic (those two in Plus).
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

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Daily Challenge")
                DailyLadder(day: today)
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
                Text("You missed \(day.date().formatted(.dateTime.weekday(.wide))). Clear five of its dailies \(daysLeft == 0 ? "today" : "within \(daysLeft + 1) days") to count it.")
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

/// A day's daily ladder: one row of the player's own five puzzles per tier, gentlest first.
/// The first tier is open; each later one opens once the tier before it is cleared that day, or
/// right away once the player has mastered the tier before (cleared it three days in a row).
/// Only the next closed tier is shown. Tiers in Plus (Galactic, Cosmic) show what they are and open the Plus
/// page instead.
struct DailyLadder: View {
    let day: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @State private var showPlus = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let open = store.openDailyTiers(day)
        let policy = purchases.policy(for: store)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(DailyChallenge.tiers.enumerated()), id: \.element) { index, tier in
                let kinds = store.dailyKinds(day, tier: tier)
                let solved = store.dailyCompleted(day, tier: tier)
                let done = solved.intersection(kinds)
                if open.contains(tier) && !policy.access(to: tier).isPlayable {
                    // Opening the Plus page is navigation: no haptic.
                    Button { showPlus = true } label: { PlusTierRow(tier: tier) }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("daily-plus-\(tier.rawValue)")
                } else if open.contains(tier) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            DifficultyBadge(difficulty: tier)
                            Spacer(minLength: 0)
                            Text("\(done.count)/\(kinds.count)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(done.count == kinds.count ? .green : .white.opacity(0.7))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tier.displayName): \(done.count) of \(kinds.count) solved")
                        .accessibilityAddTraits(.isHeader)
                        ProgressView(value: Double(done.count), total: Double(kinds.count))
                            .tint(Theme.difficultyTint)
                            .accessibilityHidden(true)
                        LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                            ForEach(kinds) { kind in
                                DailyTile(kind: kind, tier: tier, done: done.contains(kind)) { play(.daily(kind, day, tier: tier)) }
                            }
                        }
                        if done.count == kinds.count {
                            DailyExtras(day: day, tier: tier, solved: solved, showPlus: $showPlus)
                        }
                    }
                } else if index > 0 && open.last == DailyChallenge.tiers[index - 1] {
                    LockedTierRow(tier: tier, previous: DailyChallenge.tiers[index - 1],
                                  inPlus: !policy.access(to: tier).isPlayable)
                }
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Galactic and Cosmic dailies are in Plus. Lunar, Solar and Stellar are free every day.")
                .presentationBackground(.ultraThinMaterial)
        }
    }
}

/// Once a tier is cleared, the rest of its puzzle types: with Plus, extra tiles that earn
/// nothing and don't count toward the ladder or streak; without it, one row about them.
private struct DailyExtras: View {
    let day: DayKey
    let tier: Difficulty
    let solved: Set<PuzzleKind>
    @Binding var showPlus: Bool
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var expanded = false

    var body: some View {
        let extras = store.dailyExtras(day, tier: tier)
        if purchases.policy(for: store).access(to: .dailyExtras).isPlayable {
            // Unfolding the list is navigation: no haptic.
            DisclosureGroup(isExpanded: $expanded) {
                LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                    ForEach(extras) { kind in
                        DailyTile(kind: kind, tier: tier, done: solved.contains(kind), isExtra: true) {
                            play(.daily(kind, day, tier: tier))
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("\(extras.count) more \(tier.displayName) puzzles, just for fun")
                    .font(.footnote.weight(.semibold))
            }
            .tint(.white)
            .accessibilityIdentifier("daily-extras-\(tier.rawValue)")
        } else {
            // Opening the Plus page is navigation: no haptic.
            Button { showPlus = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.36))
                    Text("\(extras.count) more \(tier.displayName) puzzles with Plus, just for fun")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("daily-extras-plus-\(tier.rawValue)")
        }
    }
}

/// A tier the player has reached but that needs Plus.
private struct PlusTierRow: View {
    let tier: Difficulty

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.36))
            DifficultyBadge(difficulty: tier)
            Text("\(DailyChallenge.setSize) \(tier.displayName) puzzles with Plus")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tier.displayName) dailies, in Plus")
        .accessibilityAddTraits(.isButton)
    }
}

/// A tier that isn't open yet: what opens it, with no puzzles to press.
private struct LockedTierRow: View {
    let tier: Difficulty
    let previous: Difficulty
    var inPlus = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .foregroundStyle(.white.opacity(0.5))
            DifficultyBadge(difficulty: tier, color: .white.opacity(0.5))
            Text("Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles to open\(inPlus ? " (Plus)" : "")")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tier.displayName) locked. Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles to open it.")
        .accessibilityIdentifier("daily-locked-\(tier.rawValue)")
    }
}

struct DailyTile: View {
    let kind: PuzzleKind
    var tier: Difficulty = DailyChallenge.tiers[0]
    let done: Bool
    /// A Plus extra beyond the player's five: played for fun, with no reward.
    var isExtra = false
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
        .accessibilityLabel("Daily \(kind.displayName), \(tier.displayName)\(isExtra ? ", extra" : "")\(done ? ", completed" : "")")
        // The first tier keeps the plain id; later tiers and extras name theirs, since a type can repeat.
        .accessibilityIdentifier(isExtra ? "daily-extra-\(tier.rawValue)-\(kind.rawValue)"
                                 : tier == DailyChallenge.tiers[0] ? "daily-\(kind.rawValue)" : "daily-\(tier.rawValue)-\(kind.rawValue)")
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
