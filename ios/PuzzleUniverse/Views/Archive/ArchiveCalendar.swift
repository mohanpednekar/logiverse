import PuzzleCore
import SwiftUI

/// The Archive's month calendar, shared by the By date view and one puzzle's days: weekday
/// headers in the device's order, a month at a time, arrows or a sideways swipe between months
/// from launch to today. Days outside the archive (before launch, after today) show only
/// their number. Moving between months is navigation, so it plays no haptic.
struct ArchiveCalendar<Cell: View>: View {
    /// Every month with archive days, oldest first. Must not be empty.
    let months: [CalendarMonth]
    @Binding var shown: CalendarMonth
    /// Whether a day has something to show: a day in the archive (and, for one puzzle, in the
    /// player's ladder that day).
    let isActive: (DayKey) -> Bool
    /// The cell for an active day, a button or link the caller builds.
    @ViewBuilder let cell: (DayKey) -> Cell

    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .callout) private var cellHeight: CGFloat = 46

    private var index: Int { months.firstIndex(of: shown) ?? months.count - 1 }

    var body: some View {
        VStack(spacing: 10) {
            header
            weekdayRow
            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(shown.grid(firstWeekday: calendar.firstWeekday).enumerated()), id: \.offset) { _, day in
                    if let day {
                        if isActive(day) {
                            cell(day)
                                .frame(maxWidth: .infinity, minHeight: cellHeight)
                        } else {
                            Text("\(day.day)")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.22))
                                .frame(maxWidth: .infinity, minHeight: cellHeight)
                                .accessibilityHidden(true)
                        }
                    } else {
                        Color.clear.frame(minHeight: cellHeight).accessibilityHidden(true)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    step(value.translation.width < 0 ? 1 : -1)
                }
            )
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var header: some View {
        HStack {
            Button { step(-1) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
            }
            .disabled(index == 0)
            .accessibilityLabel("Previous month")
            .accessibilityIdentifier("archive-month-previous")
            Spacer()
            Text(shown.firstDay.archiveDateTitle(template: "MMMM yyyy"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("archive-month")
            Spacer()
            Button { step(1) } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 44, height: 44)
            }
            .disabled(index == months.count - 1)
            .accessibilityLabel("Next month")
            .accessibilityIdentifier("archive-month-next")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var weekdayRow: some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = max(0, min(6, calendar.firstWeekday - 1))
        let ordered = Array(symbols[first...] + symbols[..<first])
        return HStack(spacing: 4) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func step(_ by: Int) {
        let next = index + by
        guard months.indices.contains(next) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { shown = months[next] }
    }
}

/// What a day in the By date calendar shows at a glance.
struct ArchiveDayStatus {
    enum Reward: Equatable { case star, nebula, supernova }

    /// Puzzles solved that day, out of `total` in the levels the player can open.
    var solved = 0
    var total = 0
    /// The best reward the day earned, if any.
    var reward: Reward?
    /// A freeze covered the day.
    var frozen = false
    /// A missed day that solving now would still mend.
    var mendable = false
    /// Older than the free week, without Infinity.
    var locked = false

    /// Display earned rewards, not merely completed tiers. Stars count only inside the repair window;
    /// the two larger daily rewards can still be earned on older Infinity days.
    @MainActor
    mutating func applyRewards(day: DayKey, clearedTiers: Int, streak: StreakSummary) {
        if clearedTiers == DailyChallenge.tiers.count {
            reward = .supernova
        } else if clearedTiers >= ProgressStore.tierRewardTiers {
            reward = .nebula
        } else if streak.stars.contains(day) {
            reward = .star
        } else {
            reward = nil
        }
        frozen = streak.frozenDays.contains(day)
        mendable = streak.stars.first.map { day > $0 && streak.repairable.contains(day) } ?? false
    }
}

/// One day in the By date calendar: its number inside a ring that fills with puzzles solved,
/// and one mark below for the day's reward, a freeze or a day that can still be mended. No row
/// of stars, so nothing reads as a difficulty rating.
struct ArchiveDateCell: View {
    let day: DayKey
    let isToday: Bool
    let status: ArchiveDayStatus

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(.white.opacity(status.locked ? 0.06 : 0.12), lineWidth: 3)
                if status.total > 0, status.solved > 0, !status.locked {
                    Circle()
                        .trim(from: 0, to: CGFloat(status.solved) / CGFloat(status.total))
                        .stroke(status.solved == status.total ? Color.green : Theme.difficultyTint,
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if isToday {
                    Circle().stroke(.white, lineWidth: 1).padding(-3)
                }
                Text("\(day.day)")
                    .font(.callout.weight(isToday ? .bold : .medium).monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(.white.opacity(status.locked ? 0.4 : 1))
                    .padding(4)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 34)
            mark
                .font(.system(size: 9, weight: .bold))
                .frame(height: 10)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    @ViewBuilder private var mark: some View {
        if status.locked {
            Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.4))
        } else if let reward = status.reward {
            switch reward {
            case .supernova: Image(systemName: "sun.max.fill").foregroundStyle(.orange)
            case .nebula: Image(systemName: "sparkles").foregroundStyle(.pink)
            case .star: Image(systemName: "star.fill").foregroundStyle(.yellow)
            }
        } else if status.frozen {
            Image(systemName: "snowflake").foregroundStyle(.cyan)
        } else if status.mendable {
            Image(systemName: "bandage.fill").foregroundStyle(.orange)
        } else {
            Color.clear
        }
    }

    private var label: String {
        var parts = [day.archiveDateTitle(template: "EEEE MMMM d")]
        if isToday { parts.append("today") }
        if status.locked {
            parts.append("comes with Eternity or Infinity")
        } else {
            parts.append("\(status.solved) of \(status.total) Stardust")
            switch status.reward {
            case .supernova: parts.append(DailyRewards.fullClearReward)
            case .nebula: parts.append(DailyRewards.tierReward)
            case .star: parts.append("streak star")
            case nil:
                if status.frozen { parts.append("covered by a freeze") }
                if status.mendable { parts.append("can still be mended") }
            }
        }
        return parts.joined(separator: ", ")
    }
}

/// What the marks under the By date calendar's days mean.
struct ArchiveLegend: View {
    private struct Item: Identifiable {
        let symbol: String
        let tint: Color
        let text: String
        var id: String { text }
    }

    private let items = [
        Item(symbol: "star.fill", tint: .yellow, text: "Streak star"),
        Item(symbol: "sparkles", tint: .pink, text: DailyRewards.tierReward),
        Item(symbol: "sun.max.fill", tint: .orange, text: DailyRewards.fullClearReward),
        Item(symbol: "snowflake", tint: .cyan, text: "Freeze"),
        Item(symbol: "bandage.fill", tint: .orange, text: "Can mend"),
        Item(symbol: "lock.fill", tint: .white.opacity(0.5), text: "Eternity or Infinity"),
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(items) { item in
                Label {
                    Text(item.text).foregroundStyle(.white.opacity(0.7))
                } icon: {
                    Image(systemName: item.symbol).foregroundStyle(item.tint)
                }
                .font(.caption)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
