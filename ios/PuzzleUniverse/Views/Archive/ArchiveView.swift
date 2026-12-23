import PuzzleCore
import SwiftUI

/// The Archive, opened from Profile: every daily since launch, browsed by date (months, then days) or by
/// puzzle (one type, every day of it). The last week is free for everyone; older days are in
/// Plus. Old puzzles are rebuilt from their date, exactly as they were.
struct ArchiveView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("archive-browse") private var browse: ArchiveBrowse = .byDate
    @State private var showPlus = false

    var body: some View {
        let policy = purchases.policy(for: store)
        let months = policy.archiveMonths(today: today)
        ScrollViewReader { proxy in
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
            .toolbar {
                if browse == .byDate && months.count > 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        // Jumping to a month is navigation: no haptic.
                        Menu {
                            ForEach(months) { month in
                                Button(monthName(month)) {
                                    withAnimation { proxy.scrollTo(month.id, anchor: .top) }
                                }
                            }
                        } label: {
                            Image(systemName: "calendar")
                        }
                        .accessibilityLabel("Jump to month")
                        .accessibilityIdentifier("archive-jump")
                    }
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

    private func byDate(_ months: [ArchiveMonth], policy: AccessPolicy) -> some View {
        ForEach(months) { month in
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: monthName(month))
                ForEach(month.days, id: \.self) { day in
                    let cleared = store.dailyTiersCleared(day)
                    // Tiers in Plus count only for players who can open them.
                    let tiers = DailyChallenge.tiers.filter { policy.access(to: $0).isPlayable }
                    let done = store.dailySolvedCount(day, tiers: tiers)
                    let total = tiers.count * DailyChallenge.setSize
                    // Opening a day is navigation; the haptic comes when a game starts.
                    if policy.access(toDaily: day, today: today).isPlayable {
                        NavigationLink {
                            ArchiveDayView(day: day, today: today)
                        } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, cleared: cleared, locked: false)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("archive-\(day)")
                    } else {
                        Button { showPlus = true } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, cleared: cleared, locked: true)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("archive-\(day)")
                    }
                }
            }
            .padding(.top, 4)
            .id(month.id)
        }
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

/// A month's name and year, such as "December 2026".
func monthName(_ month: ArchiveMonth) -> String {
    month.firstDay.date().formatted(.dateTime.month(.wide).year())
}

/// "Today", "Yesterday", then the weekday and date.
func archiveDayTitle(_ day: DayKey, today: DayKey) -> String {
    switch today.days(to: day) {
    case 0: "Today"
    case -1: "Yesterday"
    default: day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

private struct ArchiveRow: View {
    let day: DayKey
    let today: DayKey
    let done: Int
    let total: Int
    /// Ladder levels cleared that day.
    let cleared: Int
    let locked: Bool

    var body: some View {
        let title = archiveDayTitle(day, today: today)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                if cleared > 0 {
                    Text("\(cleared) \(cleared == 1 ? "level" : "levels") cleared")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer()
            if locked {
                Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.5))
            } else {
                Text("\(done)/\(total)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(done == total ? .green : .white.opacity(0.7))
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(locked ? "needs Infinity" : "\(done) of \(total) solved")")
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

/// Every day's daily of one puzzle type, newest first and grouped by month. Tapping a day
/// plays it; a day outside the free window opens Plus instead (through the stack's lock check).
struct ArchiveKindView: View {
    let kind: PuzzleKind
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play

    var body: some View {
        let policy = purchases.policy(for: store)
        let progress = policy.archiveProgress(of: kind, today: today, player: store.playerSeed) { store.dailyCompleted($0, tier: $1) }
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
                ForEach(policy.archiveMonths(of: kind, today: today, player: store.playerSeed)) { month in
                    SectionTitle(text: monthName(month)).padding(.top, 8)
                    ForEach(month.days, id: \.self) { day in
                        // The lowest level of the player's ladder that day that has this type.
                        let tier = DailyChallenge.archiveTier(of: kind, on: day, player: store.playerSeed) ?? DailyChallenge.tiers[0]
                        let solved = store.dailyCompleted(day, tier: tier).contains(kind)
                        let locked = !policy.access(toDaily: day, today: today).isPlayable
                            || !policy.access(to: tier).isPlayable
                            || !store.openDailyTiers(day).contains(tier)
                        // Starting a game plays the usual confirm haptic (in GameStack); a locked
                        // day or level opens what unlocks it there instead, with no haptic.
                        Button { play(.daily(kind, day, tier: tier)) } label: {
                            ArchiveKindDayRow(kind: kind, day: day, today: today, tier: tier, solved: solved, locked: locked)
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

private struct ArchiveKindDayRow: View {
    let kind: PuzzleKind
    let day: DayKey
    let today: DayKey
    let tier: Difficulty
    let solved: Bool
    let locked: Bool

    var body: some View {
        let title = archiveDayTitle(day, today: today)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                DifficultyBadge(difficulty: tier, color: kind.color)
            }
            Spacer()
            if locked {
                Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.5))
            } else if solved {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
            } else {
                Image(systemName: "play.fill").foregroundStyle(kind.color)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .cosmicCard(kind.color, radius: 14, emphasis: solved ? 0.55 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(tier.displayName), \(locked ? "locked" : solved ? "solved" : "not solved yet")")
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
