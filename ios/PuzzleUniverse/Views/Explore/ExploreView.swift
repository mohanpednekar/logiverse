import PuzzleCore
import SwiftUI

/// Explore: every puzzle type as a planet floating in space, three to a row, with no card around
/// it, so puzzle types never look like the packs on Worlds or the daily tiles on Today. Tapping a
/// planet picks a difficulty for a fresh, generated puzzle. Expedition, at the top, swaps the grid
/// for a map of the same planets to travel across; League, under it, swaps it for the weekly league.
struct ExploreView: View {
    let today: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosing: PuzzleKind?
    /// Whether the Expedition map is showing in place of the grid (kept across launches).
    @SceneStorage("explore.expedition") private var onExpedition = false
    /// Whether the weekly league is showing in place of the grid (kept across launches).
    @SceneStorage("explore.league") private var onLeague = false
    /// Bumped at local midnight so the League card moves on to the new day by itself.
    @State private var midnightTick = 0

    /// The real day: `today` only refreshes when the app comes back or the dev clock moves.
    private var day: DayKey { max(today, DayKey(date: store.now())) }

    var body: some View {
        let _ = store.clockRevision // dev mode's time skips move the day
        let _ = midnightTick
        Group {
            if onExpedition {
                // Opening and leaving the map is navigation: no haptic.
                ExpeditionView { onExpedition = false }
            } else if onLeague {
                // Opening and leaving the league is navigation: no haptic.
                LeagueView(today: today) { onLeague = false }
            } else {
                planets
            }
        }
        .sheet(item: $choosing) { kind in
            NewGameSheet(kind: kind) { difficulty in
                choosing = nil
                play(.new(kind, difficulty))
            } startAdUnlocked: { difficulty in
                choosing = nil
                play.adUnlocked(.new(kind, difficulty))
            }
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
        // Settle a finished league week here too, so the League card never shows a week that
        // has ended (its tries would read 0 until League was opened). Only a player who has
        // joined: opening League is what joins, and Explore alone never does.
        .task(id: day) {
            if store.league.hasJoined { await store.settleLeague(today: day) }
            let wait = day.offset(by: 1).date().timeIntervalSince(store.now())
            try? await Task.sleep(for: .seconds(max(1, wait + 1)))
            if !Task.isCancelled { midnightTick += 1 }
        }
    }

    private var planets: some View {
        TabScreen {
            TabHeader(title: "Explore", subtitle: "Start a fresh puzzle on any planet. Every one is provably solvable.")
            ExpeditionCard(solved: store.expeditionSitesSolved) { onLeague = false; onExpedition = true }
            LeagueEntryCard(state: store.league, today: day) {
                onExpedition = false
                onLeague = true
            }
            grid(PuzzleKind.allCases.filter { !$0.isBranded })
            // Types sold under a brand name sit apart, each with a credit to its creator and brand.
            let branded = PuzzleKind.allCases.filter(\.isBranded)
            if !branded.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Named puzzles").font(.headline)
                    Text("Puzzles best known by a brand name. Each one credits its creator and brand.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                grid(branded)
            }
        }
    }
}

extension ExploreView {
    private func grid(_ kinds: [PuzzleKind]) -> some View {
        LazyVGrid(columns: tileColumns(compact: 3, regular: 5, sizeClass: sizeClass, typeSize: typeSize, spacing: 8), spacing: 14) {
            ForEach(kinds) { kind in
                // Opening the difficulty sheet is navigation; the haptic comes when a game starts.
                KindCard(kind: kind, solved: store.stats(for: kind).solved) { choosing = kind }
            }
        }
    }
}

private struct KindCard: View {
    let kind: PuzzleKind
    let solved: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var planet: CGFloat = 42

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PlanetBadge(kind: kind, size: planet)
                    .padding(.vertical, 6)
                Text(kind.displayName)
                    .font(.footnote.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                Text(solved > 0 ? "\(solved) solved" : kind.planetName)
                    .font(.caption2)
                    .foregroundStyle(solved > 0 ? .white.opacity(0.6) : kind.color)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(kind.displayName), \(kind.planetName)\(solved > 0 ? ", \(solved) solved" : "")")
        .accessibilityIdentifier("explore-\(kind.rawValue)")
    }
}

/// The way into the weekly league: the player's league and today's tries.
private struct LeagueEntryCard: View {
    let state: LeagueState
    let today: DayKey
    let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var emblem: CGFloat = 44

    private var detail: String {
        guard state.hasJoined else { return "A new league puzzle every day. Time is the score, and the fastest climb." }
        if state.unseenResult != nil { return "Last week's result is in." }
        let left = state.triesLeft(today: today)
        if let best = state.day(today).bestSeconds {
            return "Today's best \(best.clockString) · \(left) \(left == 1 ? "try" : "tries") left"
        }
        return "\(left) \(left == 1 ? "try" : "tries") left today"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: state.league.symbol)
                    .font(.system(size: emblem * 0.5, weight: .bold))
                    .foregroundStyle(state.league.color)
                    .frame(width: emblem, height: emblem)
                    .background(state.league.color.opacity(0.18), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.hasJoined ? "League · \(state.league.displayName)" : "League")
                        .font(.headline)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cosmicCard(state.league.color, radius: 18, emphasis: 1.1)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("explore-league")
    }
}

/// The way into Expedition: a small cosmos and how far the player has travelled.
private struct ExpeditionCard: View {
    let solved: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var dot: CGFloat = 26

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    PlanetDot(kind: .sudoku, size: dot).offset(x: -dot * 0.55, y: dot * 0.35)
                    PlanetDot(kind: .nonogram, size: dot * 0.8).offset(x: dot * 0.6, y: dot * 0.2)
                    PlanetDot(kind: .maze, size: dot * 0.65).offset(x: dot * 0.05, y: -dot * 0.5)
                    Image(systemName: "location.north.fill")
                        .font(.system(size: dot * 0.42, weight: .black))
                        .rotationEffect(.degrees(35))
                        .offset(x: -dot * 0.05, y: dot * 0.1)
                        .shadow(color: Theme.hint, radius: 4)
                }
                .frame(width: dot * 2.4, height: dot * 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Expedition")
                        .font(.headline)
                    Text(solved == 0
                         ? "Cross the cosmos from star to star and land on every planet."
                         : "\(solved) of \(Expedition.totalSites) sites explored. Your ship is waiting.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cosmicCard(Color(red: 0.62, green: 0.50, blue: 1.0), radius: 18, emphasis: 1.3)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("explore-expedition")
    }
}
