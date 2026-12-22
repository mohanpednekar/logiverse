import PuzzleCore
import SwiftUI

/// Every day's dailies since launch, newest first. The last week is free for everyone;
/// older days are in Plus. Old puzzles are rebuilt from their date, exactly as they were.
struct ArchiveView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false

    var body: some View {
        let policy = purchases.policy(for: store)
        List {
            Section {
                ForEach(policy.archiveDays(today: today), id: \.self) { day in
                    let kinds = DailyChallenge.kinds(on: day)
                    let done = store.dailyCompleted(day).intersection(kinds).count
                    let total = kinds.count
                    if policy.access(toDaily: day, today: today).isPlayable {
                        NavigationLink {
                            ArchiveDayView(day: day, today: today)
                        } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, locked: false)
                        }
                        .accessibilityIdentifier("archive-\(day)")
                    } else {
                        Button { showPlus = true } label: {
                            ArchiveRow(day: day, today: today, done: done, total: total, locked: true)
                        }
                        .accessibilityIdentifier("archive-\(day)")
                    }
                }
            } footer: {
                Text(purchases.hasPlus ? "Every daily since launch is yours to play."
                     : "The last \(purchases.rules.freeArchiveDays) days are free. Older days are in Plus.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { StarfieldBackground() }
        .navigationTitle("Past dailies")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Dailies older than a week are in Plus. The last 7 days are free.")
                .presentationBackground(.ultraThinMaterial)
        }
    }
}

private struct ArchiveRow: View {
    let day: DayKey
    let today: DayKey
    let done: Int
    let total: Int
    let locked: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                DifficultyBadge(difficulty: DailyChallenge.difficulty(for: day))
            }
            Spacer()
            if locked {
                Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.5))
            } else {
                Text("\(done)/\(total)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(done == total ? .green : .white.opacity(0.7))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(locked ? "in Plus" : "\(done) of \(total) solved")")
    }

    private var title: String {
        switch today.days(to: day) {
        case 0: "Today"
        case -1: "Yesterday"
        default: day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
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
        let kinds = DailyChallenge.kinds(on: day)
        let done = store.dailyCompleted(day).intersection(kinds)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    DifficultyBadge(difficulty: DailyChallenge.difficulty(for: day))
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
