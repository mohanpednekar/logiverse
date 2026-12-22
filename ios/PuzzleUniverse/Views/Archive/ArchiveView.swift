import PuzzleCore
import SwiftUI

/// The Archive tab: every daily since launch, browsed by date (months, then days) or by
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
            TabScreen {
                TabHeader(title: "Archive", subtitle: subtitle) {
                    if browse == .byDate && months.count > 1 {
                        // Jumping to a month is navigation: no haptic.
                        Menu {
                            ForEach(months) { month in
                                Button(monthName(month)) {
                                    withAnimation { proxy.scrollTo(month.id, anchor: .top) }
                                }
                            }
                        } label: {
                            Image(systemName: "calendar")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Theme.panel, in: Circle())
                                .overlay(Circle().strokeBorder(Theme.panelStroke))
                        }
                        .accessibilityLabel("Jump to month")
                        .accessibilityIdentifier("archive-jump")
                    }
                }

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
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Dailies older than a week are in Plus. The last 7 days are free.")
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private var subtitle: String {
        purchases.hasPlus ? "Every daily since launch, by date or by puzzle."
            : "The last \(purchases.rules.freeArchiveDays) days are free. Older days are in Plus."
    }

    private func byDate(_ months: [ArchiveMonth], policy: AccessPolicy) -> some View {
        ForEach(months) { month in
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: monthName(month))
                ForEach(month.days, id: \.self) { day in
                    let done = store.dailyCompleted(day).count
                    let total = DailyChallenge.kinds(on: day).count
                    // Opening a day is navigation; the haptic comes when a game starts.
                    if policy.access(toDaily: day, today: today).isPlayable {
                        NavigationLink {
                            ArchiveDayView(day: day, today: today)
                        } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, locked: false)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("archive-\(day)")
                    } else {
                        Button { showPlus = true } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, locked: true)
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
                let progress = policy.archiveProgress(of: kind, today: today) { store.dailyCompleted($0) }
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
    let locked: Bool

    var body: some View {
        let title = archiveDayTitle(day, today: today)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                DifficultyStars(difficulty: DailyChallenge.difficulty(for: day))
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
        .accessibilityLabel("\(title), \(locked ? "in Plus" : "\(done) of \(total) solved")")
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
/// plays it; a day outside the free window opens Plus instead (through the tab's lock check).
struct ArchiveKindView: View {
    let kind: PuzzleKind
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play

    var body: some View {
        let policy = purchases.policy(for: store)
        let progress = policy.archiveProgress(of: kind, today: today) { store.dailyCompleted($0) }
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
                ForEach(policy.archiveMonths(of: kind, today: today)) { month in
                    SectionTitle(text: monthName(month)).padding(.top, 8)
                    ForEach(month.days, id: \.self) { day in
                        let solved = store.dailyCompleted(day).contains(kind)
                        let locked = !policy.access(toDaily: day, today: today).isPlayable
                        // Starting a game plays the usual confirm haptic (in GameStack); a locked
                        // day opens Plus there instead, with no haptic.
                        Button { play(.daily(kind, day)) } label: {
                            ArchiveKindDayRow(kind: kind, day: day, today: today, solved: solved, locked: locked)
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
        .navigationTitle(kind.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ArchiveKindDayRow: View {
    let kind: PuzzleKind
    let day: DayKey
    let today: DayKey
    let solved: Bool
    let locked: Bool

    var body: some View {
        let title = archiveDayTitle(day, today: today)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                DifficultyStars(difficulty: DailyChallenge.difficulty(for: day))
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
        .accessibilityLabel("\(title), \(locked ? "in Plus" : solved ? "solved" : "not solved yet")")
    }
}

/// One past day's dailies, played and scored like the day itself. Solving one inside the
/// repair window mends a missed day in the streak.
struct ArchiveDayView: View {
    let day: DayKey
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let done = store.dailyCompleted(day)
        let kinds = DailyChallenge.kinds(on: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    DifficultyStars(difficulty: DailyChallenge.difficulty(for: day))
                    Spacer()
                    Text("\(done.count)/\(kinds.count)")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                    ForEach(kinds) { kind in
                        DailyTile(kind: kind, done: done.contains(kind)) { play(.daily(kind, day)) }
                    }
                }
            }
            .padding(20)
        }
        .background { StarfieldBackground() }
        .navigationTitle(day.date().formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
    }
}
