import PuzzleCore
import SwiftUI

private let earnedGold = Color(red: 1.0, green: 0.80, blue: 0.36)

/// A badge: gold when earned, a faint outline until then.
struct AchievementBadge: View {
    let achievement: Achievement
    let earned: Bool
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle()
                .fill(earned ? earnedGold.opacity(0.22) : Color.white.opacity(0.05))
            Circle()
                .strokeBorder(earned ? earnedGold.opacity(0.8) : Color.white.opacity(0.18),
                              style: StrokeStyle(lineWidth: 1.5, dash: earned ? [] : [3, 3]))
            Image(systemName: achievement.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(earned ? earnedGold : Color.white.opacity(0.35))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One line for an achievement just earned (the completion screen and the toast).
struct AchievementEarnedRow: View {
    let achievement: Achievement

    var body: some View {
        HStack(spacing: 10) {
            AchievementBadge(achievement: achievement, earned: true, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(achievement.title).font(.subheadline.weight(.semibold))
                Text(achievement.detail).font(.caption).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Achievement earned: \(achievement.title). \(achievement.detail)")
    }
}

/// Profile's achievements tile: how many are earned and the latest few.
struct AchievementsTile: View {
    let progress: AchievementProgress

    var body: some View {
        let total = Achievements.all.count
        let latest = Achievements.all
            .compactMap { a in progress.earnedDate(a.id).map { (a, $0) } }
            .sorted { $0.1 > $1.1 }
            .prefix(4)
            .map(\.0)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(progress.earnedCount) of \(total)")
                    .font(.title3.bold().monospacedDigit())
                Text(progress.earnedCount == 0 ? "Solve a puzzle to earn your first." : "achievements earned")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer(minLength: 0)
            HStack(spacing: -8) {
                ForEach(latest) { a in AchievementBadge(achievement: a, earned: true, size: 34) }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.4))
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Achievements, \(progress.earnedCount) of \(total) earned")
    }
}

/// Every achievement, grouped, with how to earn the ones still to come.
struct AchievementsView: View {
    @Environment(ProgressStore.self) private var store

    var body: some View {
        let progress = store.achievements
        List {
            ForEach(Achievement.Category.allCases, id: \.self) { category in
                let items = Achievements.all.filter { $0.category == category }
                if !items.isEmpty {
                    Section(category.rawValue) {
                        ForEach(items) { a in row(a, earnedOn: progress.earnedDate(a.id)) }
                    }
                }
            }
            Section {
                Text("Every achievement can be earned for free. Levels that need Infinity don't count toward any of them.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .clearsTabBar()
        .navigationTitle("Achievements")
        .accessibilityIdentifier("achievements-list")
    }

    private func row(_ a: Achievement, earnedOn: Date?) -> some View {
        HStack(spacing: 12) {
            AchievementBadge(achievement: a, earned: earnedOn != nil)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.title).font(.headline)
                    .foregroundStyle(earnedOn != nil ? .primary : .secondary)
                Text(a.detail).font(.subheadline).foregroundStyle(.secondary)
                if let earnedOn {
                    Text("Earned \(earnedOn.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(earnedGold)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(a.title), \(earnedOn != nil ? "earned" : "not yet earned"). \(a.detail)")
    }
}

/// A short banner for achievements earned outside a game (such as coming back after a while).
/// It plays no haptic: nothing the player touched caused it.
struct AchievementToast: View {
    let ids: [AchievementID]

    var body: some View {
        VStack(spacing: 6) {
            ForEach(ids.prefix(2)) { id in AchievementEarnedRow(achievement: Achievements.info(id)) }
        }
        .padding(14)
        .frame(maxWidth: 420)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(earnedGold.opacity(0.5)))
        .padding(.horizontal, 16)
        .accessibilityIdentifier("achievement-toast")
    }
}
