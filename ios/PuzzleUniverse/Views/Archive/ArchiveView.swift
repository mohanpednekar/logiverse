import PuzzleCore
import SwiftUI

/// The Archive, opened from Profile: every daily since launch, browsed by date (a month
/// calendar, then a day) or by puzzle (one type, every day of it in the same calendar). The last week is free for everyone; older days are in
/// Plus. Old puzzles are rebuilt from their date, exactly as they were.
struct ArchiveView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("archive-browse") private var browse: ArchiveBrowse = .byDate
    @State private var showPlus = false
    /// The month on screen; nil until the player moves, which means today's month.
    @State private var month: CalendarMonth?

    var body: some View {
        let policy = purchases.policy(for: store)
        let months = policy.calendarMonths(today: today)
        TabScreen(title: "Archive") {
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)

            // Switching views is navigation: no haptic.
            Picker("Browse", selection: $browse) {
                Text("By date").tag(ArchiveBrowse.byDate)
                Text("By puzzle").tag(ArchiveBrowse.byPuzzle)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("archive-browse")

            if months.isEmpty {
                Text("The archive starts on launch day.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                switch browse {
                case .byDate: byDate(months, policy: policy)
                case .byPuzzle: byPuzzle(policy: policy)
                }
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Daily challenges older than a week come with Logiverse Infinity. The last 7 days are free.")
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private var subtitle: String {
        purchases.hasPlus ? "Every daily challenge since launch, by date or by puzzle."
            : "The last \(purchases.rules.freeArchiveDays) days are free. Older days come with Infinity."
    }

    @ViewBuilder
    private func byDate(_ months: [CalendarMonth], policy: AccessPolicy) -> some View {
        let streak = store.streak(today: today)
        let shown = Binding(get: { month.flatMap { months.contains($0) ? $0 : nil } ?? months[months.count - 1] },
                            set: { month = $0 })
        ArchiveCalendar(months: months, shown: shown,
                        isActive: { policy.isArchiveDay($0, today: today) }) { day in
            let status = dayStatus(day, streak: streak, policy: policy)
            // Opening a day is navigation; the haptic comes when a game starts.
            if status.locked {
                Button { showPlus = true } label: {
                    ArchiveDateCell(day: day, isToday: day == today, status: status)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("archive-\(day)")
            } else {
                NavigationLink {
                    ArchiveDayView(day: day, today: today)
                } label: {
                    ArchiveDateCell(day: day, isToday: day == today, status: status)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("archive-\(day)")
            }
        }
        ArchiveLegend()
    }

    /// Everything a By date cell shows about a day.
    private func dayStatus(_ day: DayKey, streak: StreakSummary, policy: AccessPolicy) -> ArchiveDayStatus {
        // Tiers in Infinity count only for players who can open them.
        let tiers = DailyChallenge.tiers.filter { policy.access(to: $0).isPlayable }
        let cleared = store.dailyTiersCleared(day)
        var status = ArchiveDayStatus()
        status.locked = !policy.access(toDaily: day, today: today).isPlayable
        status.solved = store.dailySolvedCount(day, tiers: tiers)
        status.total = tiers.count * DailyChallenge.setSize
        if cleared == DailyChallenge.tiers.count {
            status.reward = .supernova
        } else if cleared >= ProgressStore.tierRewardTiers {
            status.reward = .nebula
        } else if store.hasDailyStar(day) {
            status.reward = .star
        }
        status.frozen = streak.frozenDays.contains(day)
        // As on Today: a missed day after the first star, still inside the repair window.
        if let first = streak.stars.first {
            status.mendable = day > first && streak.repairable.contains(day)
        }
        return status
    }

    private func byPuzzle(policy: AccessPolicy) -> some View {
        LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
            ForEach(PuzzleKind.allCases) { kind in
                let progress = policy.archiveProgress(of: kind, today: today, player: store.playerSeed) { store.dailyCompleted($0, tier: $1) }
                // Opening a puzzle's days is navigation; the haptic comes when a game starts.
                NavigationLink {
                    ArchiveKindView(kind: kind, today: today)
                } label: {
                    ArchiveKindCard(kind: kind, progress: progress)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("archive-kind-\(kind.rawValue)")
            }
        }
    }
}

/// "Today", "Yesterday", then the weekday and date.
func archiveDayTitle(_ day: DayKey, today: DayKey) -> String {
    switch today.days(to: day) {
    case 0: "Today"
    case -1: "Yesterday"
    default: day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

private struct ArchiveKindCard: View {
    let kind: PuzzleKind
    let progress: ArchiveKindProgress
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 36

    var body: some View {
        HStack(spacing: 10) {
            PlanetDot(kind: kind, size: dot)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.displayName)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(progress.solved) of \(progress.total) solved")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(progress.total > 0 && progress.solved == progress.total ? .green : .white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .cosmicCard(kind.color, radius: 16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind.displayName), \(progress.solved) of \(progress.total) days solved")
    }
}

/// Every day's daily of one puzzle type, in the same month calendar as By date: only the days
/// whose ladder had this type are active. Tapping a day plays it; a day outside the free window
/// or a level not open yet opens what unlocks it instead (through the stack's lock check).
struct ArchiveKindView: View {
    let kind: PuzzleKind
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @State private var month: CalendarMonth?

    var body: some View {
        let policy = purchases.policy(for: store)
        let progress = policy.archiveProgress(of: kind, today: today, player: store.playerSeed) { store.dailyCompleted($0, tier: $1) }
        let months = policy.calendarMonths(today: today)
        let days = Set(policy.archiveDays(of: kind, today: today, player: store.playerSeed))
        let shown = Binding(get: { month.flatMap { months.contains($0) ? $0 : nil } ?? months.last ?? CalendarMonth(containing: today) },
                            set: { month = $0 })
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    PlanetDot(kind: kind, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.planetName).font(.caption.weight(.semibold)).foregroundStyle(kind.color)
                        Text("\(progress.solved) of \(progress.total) days solved")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                if !months.isEmpty {
                    ArchiveCalendar(months: months, shown: shown, isActive: { days.contains($0) }) { day in
                        // The lowest level of the player's ladder that day that has this type.
                        let tier = DailyChallenge.archiveTier(of: kind, on: day, player: store.playerSeed) ?? DailyChallenge.tiers[0]
                        let solved = store.dailyCompleted(day, tier: tier).contains(kind)
                        let locked = !policy.access(toDaily: day, today: today).isPlayable
                            || !policy.access(to: tier).isPlayable
                            || !store.openDailyTiers(day).contains(tier)
                        // Starting a game plays the usual confirm haptic (in GameStack); a locked
                        // day or level opens what unlocks it there instead, with no haptic.
                        Button { play(.daily(kind, day, tier: tier)) } label: {
                            ArchiveKindDayCell(kind: kind, day: day, today: today, tier: tier, solved: solved, locked: locked)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("archive-\(kind.rawValue)-\(day)")
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background { StarfieldBackground() }
        .clearsTabBar()
        .navigationTitle(kind.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One day of one puzzle type: its number in the type's colour, with a tick when solved and a
/// lock when it isn't open.
private struct ArchiveKindDayCell: View {
    let kind: PuzzleKind
    let day: DayKey
    let today: DayKey
    let tier: Difficulty
    let solved: Bool
    let locked: Bool

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().fill(kind.color.opacity(locked ? 0.06 : solved ? 0.45 : 0.18))
                Circle().strokeBorder(kind.color.opacity(locked ? 0.15 : 0.6), lineWidth: day == today ? 2 : 1)
                Text("\(day.day)")
                    .font(.callout.weight(day == today ? .bold : .medium).monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(.white.opacity(locked ? 0.4 : 1))
                    .padding(4)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 34)
            Group {
                if locked {
                    Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.4))
                } else if solved {
                    Image(systemName: "checkmark").foregroundStyle(.green)
                } else {
                    Color.clear
                }
            }
            .font(.system(size: 9, weight: .bold))
            .frame(height: 10)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(archiveDayTitle(day, today: today)), \(tier.displayName), \(locked ? "locked" : solved ? "solved" : "not solved yet")")
    }
}

/// One past day's daily ladder, played and scored like the day itself. Solving one inside the
/// repair window mends a missed day in the streak.
struct ArchiveDayView: View {
    let day: DayKey
    let today: DayKey

    var body: some View {
        ScrollView {
            DailyLadder(day: day)
                .padding(20)
        }
        .background { StarfieldBackground() }
        .clearsTabBar()
        .measuresPageRoom()
        .navigationTitle(day.date().formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
    }
}
