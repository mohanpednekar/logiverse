import PuzzleCore
import SwiftUI

/// The sky behind every screen. A cosmetic only: it changes nothing about play.
/// Four are earned by streak milestones and never sold. The store rules say which of the
/// others are in Plus (three at launch), so `AccessPolicy` decides, not this file.
struct Sky: Identifiable, Hashable {
    enum Source: Hashable {
        /// Free unless the store rules put it in Plus.
        case standard
        /// Earned for good by reaching this many days in a row.
        case milestone(Int)
        case journey(animated: Bool)
    }

    let id: String
    let name: String
    let top: Color
    let bottom: Color
    /// The glow in the top corner, mixed with a screen's own accent.
    let glow: Color
    let star: Color
    let source: Source

    static let cosmos = Sky(id: "cosmos", name: "Cosmos", top: Theme.spaceTop, bottom: Theme.space,
                            glow: .clear, star: .white, source: .standard)

    static let all: [Sky] = [
        cosmos,
        Sky(id: "dawn", name: "First Light", top: Color(red: 0.30, green: 0.12, blue: 0.28), bottom: Color(red: 0.06, green: 0.04, blue: 0.12),
            glow: Color(red: 1.0, green: 0.55, blue: 0.35), star: Color(red: 1.0, green: 0.92, blue: 0.85), source: .milestone(7)),
        Sky(id: "aurora", name: "Aurora", top: Color(red: 0.04, green: 0.22, blue: 0.22), bottom: Color(red: 0.02, green: 0.05, blue: 0.10),
            glow: Color(red: 0.30, green: 1.0, blue: 0.70), star: Color(red: 0.85, green: 1.0, blue: 0.95), source: .milestone(30)),
        Sky(id: "nebula", name: "Nebula", top: Color(red: 0.32, green: 0.08, blue: 0.40), bottom: Color(red: 0.07, green: 0.02, blue: 0.12),
            glow: Color(red: 1.0, green: 0.40, blue: 0.85), star: .white, source: .milestone(100)),
        Sky(id: "supernova", name: "Supernova", top: Color(red: 0.40, green: 0.26, blue: 0.05), bottom: Color(red: 0.08, green: 0.04, blue: 0.02),
            glow: Color(red: 1.0, green: 0.85, blue: 0.35), star: Color(red: 1.0, green: 0.95, blue: 0.75), source: .milestone(365)),
        Sky(id: "deep-ocean", name: "Deep Ocean", top: Color(red: 0.03, green: 0.12, blue: 0.32), bottom: Color(red: 0.01, green: 0.03, blue: 0.09),
            glow: Color(red: 0.30, green: 0.65, blue: 1.0), star: Color(red: 0.80, green: 0.90, blue: 1.0), source: .standard),
        Sky(id: "ember", name: "Ember", top: Color(red: 0.30, green: 0.06, blue: 0.04), bottom: Color(red: 0.07, green: 0.02, blue: 0.02),
            glow: Color(red: 1.0, green: 0.35, blue: 0.20), star: Color(red: 1.0, green: 0.85, blue: 0.75), source: .standard),
        Sky(id: "eclipse", name: "Eclipse", top: Color(red: 0.08, green: 0.08, blue: 0.10), bottom: .black,
            glow: Color(red: 0.85, green: 0.85, blue: 1.0), star: Color(red: 0.90, green: 0.90, blue: 1.0), source: .standard),
    ]

    static func named(_ id: String?) -> Sky { all.first { $0.id == id } ?? cosmos }

    func isAvailable(milestonesReached: [Int], policy: AccessPolicy) -> Bool {
        switch source {
        case .milestone(let days): milestonesReached.contains(days)
        case .standard: policy.access(to: .sky(id)).isPlayable
        case .journey: true // instances exist only for confirmed earned honors
        }
    }

    func isInPlus(_ policy: AccessPolicy) -> Bool {
        source == .standard && policy.rules.needsPlus(.sky(id))
    }

    /// How to get this sky, for a locked one.
    var howToGet: String {
        switch source {
        case .standard: "With Infinity"
        case .milestone(let days): "Reach a \(days)-day streak"
        case .journey: id == WeeklyLeagueHonors.championSkyID ? "First Singularity Championship" : "Earned through exploration"
        }
    }

    /// The chosen sky while the player still has it, otherwise Cosmos: a Plus sky ends with
    /// Plus; a streak sky, once earned, stays.
    static func shown(_ id: String?, milestonesReached: [Int], policy: AccessPolicy, journeyHonors: [JourneyHonor] = []) -> Sky {
        if let earned = journeySkies(journeyHonors).first(where: { $0.id == id }) { return earned }
        let sky = named(id)
        return sky.isAvailable(milestonesReached: milestonesReached, policy: policy) ? sky : cosmos
    }

    static func journeySkies(_ honors: [JourneyHonor]) -> [Sky] {
        honors.filter { [.galaxyTheme, .animatedTheme, .exclusiveSet].contains($0.kind) }.map { honor in
            if honor.id == WeeklyLeagueHonors.championSkyID {
                return Sky(id: honor.id, name: honor.name,
                    top: Color(red: 0.12, green: 0.08, blue: 0.27), bottom: .black,
                    glow: Color(red: 0.85, green: 0.59, blue: 0.30),
                    star: Color(red: 0.93, green: 0.91, blue: 1), source: .journey(animated: true))
            }
            let hue = honor.cosmeticHue
            return Sky(id: honor.id, name: honor.name,
                top: Color(hue: hue, saturation: 0.74, brightness: 0.24),
                bottom: Color(hue: hue, saturation: 0.6, brightness: 0.045),
                glow: Color(hue: hue, saturation: 0.62, brightness: 0.95),
                star: Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.2, brightness: 1),
                source: .journey(animated: honor.kind != .galaxyTheme))
        }
    }

    var isAnimatedJourney: Bool {
        if case .journey(animated: true) = source { return true }
        return false
    }

}

private struct SkyKey: EnvironmentKey {
    static let defaultValue = Sky.cosmos
}

extension EnvironmentValues {
    /// The sky the player chose, if they still have it.
    var sky: Sky {
        get { self[SkyKey.self] }
        set { self[SkyKey.self] = newValue }
    }
}

/// Picks a sky in Settings. Locked skies say how to get them; Plus skies open the Plus page.
struct SkyPicker: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false

    var body: some View {
        let reached = store.streak(today: today).milestonesReached
        let policy = purchases.policy(for: store)
        // A chosen Plus sky falls back to Cosmos once Plus ends, so tick the sky actually shown.
        let honors = store.journeyHonors
        let shown = Sky.shown(store.settings.sky, milestonesReached: reached, policy: policy, journeyHonors: honors)
        ForEach(Sky.all + Sky.journeySkies(honors)) { sky in
            let available = sky.isAvailable(milestonesReached: reached, policy: policy)
            let chosen = shown.id == sky.id
            Button {
                if available {
                    store.settings.sky = sky.id
                    Haptics.shared.play(.toggle)
                } else if sky.isInPlus(policy) {
                    showPlus = true
                }
            } label: {
                HStack(spacing: 12) {
                    LinearGradient(colors: [sky.top, sky.bottom], startPoint: .top, endPoint: .bottom)
                        .overlay(RadialGradient(colors: [sky.glow.opacity(0.5), .clear], center: .topTrailing, startRadius: 2, endRadius: 30))
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.panelStroke))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sky.name).foregroundStyle(.white)
                        if !available {
                            Text(sky.howToGet).font(.caption).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    Spacer()
                    if chosen {
                        Image(systemName: "checkmark").foregroundStyle(.tint)
                    } else if !available {
                        Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.4))
                    }
                }
            }
            .accessibilityLabel("\(sky.name)\(chosen ? ", chosen" : available ? "" : ", locked: \(sky.howToGet)")")
            .accessibilityIdentifier("sky-\(sky.id)")
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Logiverse Infinity adds three skies. Four more are earned with streaks, for everyone.")
                .presentationBackground(.ultraThinMaterial)
        }
    }
}
