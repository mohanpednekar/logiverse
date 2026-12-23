import PuzzleCore
import SwiftUI

/// The five places in Logiverse, in the order they sit in the tab bar, with Today in the middle.
/// Each tab is short enough to take in at a glance on any iPhone; deeper content (a pack's levels,
/// the archive, a planet's records, settings) opens on demand.
enum AppTab: String, CaseIterable, Hashable {
    case worlds, expedition, today, league, profile

    var title: String {
        switch self {
        case .worlds: "Worlds"
        case .expedition: "Expedition"
        case .today: "Today"
        case .league: "League"
        case .profile: "Profile"
        }
    }

    var symbol: String {
        switch self {
        case .worlds: "globe.asia.australia.fill"
        case .expedition: "location.north.fill"
        case .today: "sun.max.fill"
        case .league: "trophy.fill"
        case .profile: "person.crop.circle.fill"
        }
    }
}

/// The tab bar: four tabs around Today, which is drawn as a large glowing body rising out of the
/// middle of the bar. The system bar can't draw one tab larger than the rest, so this is our own;
/// it keeps what the system bar gives for free: the tab bar and selected traits for VoiceOver, the
/// large content viewer at accessibility text sizes, room for the home indicator, and a tap on the
/// current tab to go back to its first page.
///
/// It floats over the pages (see `clearsTabBar`) and is hidden during games.
/// Switching tabs is navigation: no haptic (see HAPTICS.md).
struct CosmicTabBar: View {
    /// The bar's height above the home indicator.
    static let height: CGFloat = 50
    /// How far Today rises above the bar.
    static let rise: CGFloat = 24

    let selection: AppTab
    /// The player's current daily level, shown by Today.
    let level: Difficulty
    /// Last week's league result is waiting to be seen.
    let leagueNews: Bool
    let choose: (AppTab) -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button { choose(tab) } label: { label(tab) }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(tab.title)
                    .accessibilityValue(tab == .league && leagueNews ? "Last week's result is in" : "")
                    .accessibilityAddTraits(tab == selection ? .isSelected : [])
                    .accessibilityIdentifier("tab-\(tab.rawValue)")
                    .accessibilityShowsLargeContentViewer { Label(tab.title, systemImage: tab.symbol) }
            }
        }
        .frame(maxWidth: 560)
        // Today is taller than the bar and rises out of its top.
        .frame(height: Self.height, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Theme.space.opacity(0.6))
                .overlay(alignment: .top) { Theme.panelStroke.frame(height: 1) }
                .ignoresSafeArea(edges: [.horizontal, .bottom])
        }
        // Past this size, touching and holding a tab shows it large instead, as in the system bar.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func label(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return VStack(spacing: 2) {
            if tab == .today {
                TodayBody(level: level, isSelected: isSelected)
            } else {
                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 52, height: 26)
                    .background {
                        if isSelected { Capsule().fill(Theme.difficultyTint.opacity(0.32)) }
                    }
                    .overlay(alignment: .topTrailing) {
                        if tab == .league && leagueNews {
                            Circle().fill(.orange).frame(width: 9, height: 9).offset(x: -7, y: 1)
                        }
                    }
            }
            Text(tab.title)
                .font(.caption2.weight(isSelected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(isSelected ? .white : .white.opacity(0.65))
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .frame(height: tab == .today ? Self.height + Self.rise : Self.height, alignment: .bottom)
        .contentShape(Rectangle())
    }
}

/// Today's large emblem in the tab bar. A bright ring shows that it's the current tab; it is
/// dimmer, with no ring, on the others.
private struct TodayBody: View {
    let level: Difficulty
    let isSelected: Bool
    private let size: CGFloat = 52

    var body: some View {
        let glow = Color(red: 1.0, green: 0.80, blue: 0.36)
        Circle()
            .fill(RadialGradient(colors: [Color(red: 1.0, green: 0.96, blue: 0.80), Color(red: 1.0, green: 0.80, blue: 0.42)],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.7))
            .frame(width: size - 8, height: size - 8)
            .shadow(color: glow.opacity(isSelected ? 0.9 : 0.35), radius: isSelected ? 12 : 5)
            .opacity(isSelected ? 1 : 0.75)
            .frame(width: size, height: size)
            .background(Theme.space, in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(isSelected ? 0.95 : 0.25), lineWidth: isSelected ? 2 : 1) }
    }
}

extension View {
    /// Keeps a page's content clear of the tab bar, which floats over it, while its background
    /// runs on underneath. Every page inside a tab needs it, pushed ones too; `TabScreen` has it
    /// already, and games don't, because the bar hides for them.
    func clearsTabBar() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: CosmicTabBar.height).accessibilityHidden(true)
        }
    }
}
