import PuzzleCore
import SwiftUI

/// Presentation-only constructors. No store, authority, real deck, purchases,
/// first-flight marker, or completion callback can enter these previews.
@MainActor
enum DevPreviewFlight {
    static func daily(_ level: Difficulty, journey: Bool) -> SpaceFlight {
        let next = DailyChallenge.tiers.first { $0 > level }
        let body = FlightBody { LevelBody(level: level, size: $0) }
        if let next {
            return SpaceFlight(route: .travel(from: body, to: FlightBody { LevelBody(level: next, size: $0) }),
                               title: next.displayName, subtitle: "Preview only",
                               grandeur: .difficulty(next), journey: journey)
        }
        let others = DailyChallenge.tiers.filter { $0 != level }.map { tier in
            FlightBody { LevelBody(level: tier, size: $0) }
        }
        return SpaceFlight(route: .gather(body, with: others), title: "Every level cleared",
                           subtitle: "Preview only", grandeur: FlightGrandeur(1), journey: journey)
    }

    static func promotion(from league: League, journey: Bool) -> SpaceFlight? {
        guard let next = league.up else { return nil }
        return SpaceFlight(route: .travel(from: FlightBody { LeagueBody(league: league, size: $0) },
                                          to: FlightBody { LeagueBody(league: next, size: $0) }),
                           title: "Promoted to \(next.displayName)", subtitle: "Preview only",
                           grandeur: .promotion(next), journey: journey, waitsForTap: true)
    }
}

/// A local visual sandbox. The actual flight renderer is reused, but its deck
/// has independent disabled audio/haptic services and no gameplay completion
/// hooks. Haptics can be tested separately through the explicit haptics page.
struct DevVisualPreview: View {
    let close: () -> Void
    @State private var sky = Sky.cosmos
    @State private var journey = true
    @State private var deck = FlightDeck(haptics: Haptics(isEnabled: { false }), music: GameMusic())
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            StarfieldBackground().ignoresSafeArea()
            NavigationStack {
                VStack(spacing: 12) {
                    Picker("Sky", selection: $sky) {
                        ForEach(Sky.all) { item in Text(item.name).tag(item) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("dev-preview-sky")
                    LevelBody(level: .hard, size: 112)
                        .accessibilityHidden(true)
                    Text(sky.name).font(.title3.weight(.semibold))
                        .accessibilityIdentifier("dev-preview-sky-name")
                    Toggle("First-time flight", isOn: $journey)
                        .padding(.horizontal)
                    Menu("Daily flight") {
                        ForEach(DailyChallenge.tiers) { level in
                            Button("Clear of \(level.displayName)") {
                                deck.fly(DevPreviewFlight.daily(level, journey: journey))
                            }
                        }
                    }
                    .accessibilityIdentifier("dev-preview-daily-flight")
                    Menu("Promotion flight") {
                        ForEach(League.allCases.filter { $0.up != nil }) { league in
                            Button(league.displayName) {
                                if let flight = DevPreviewFlight.promotion(from: league, journey: journey) {
                                    deck.fly(flight)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("dev-preview-league-flight")
                    Text("Preview only").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { StarfieldBackground().ignoresSafeArea() }
                .navigationTitle("Visual previews")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { close() }
                        .accessibilityIdentifier("dev-preview-close")
                } }
                .modifier(FlightScreen(deck: deck))
            }
            if let flight = deck.flight { SpaceFlightView(flight: flight).id(flight.id) }
        }
        .environment(deck)
        .environment(\.sky, sky)
        .onChange(of: scenePhase, initial: true) { _, phase in deck.setActive(phase == .active) }
        .onDisappear { deck.cancel() }
    }
}
