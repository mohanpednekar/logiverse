import PuzzleCore
import SwiftUI

struct CompletionView: View {
    let session: GameSession
    let isNewBest: Bool
    let isDaily: Bool
    var pack: PuzzlePack? = nil
    var finishedPack = false
    var earnedVoyage = false
    var journeyHonors: [JourneyHonor] = []
    var grandeur: FlightGrandeur = .quiet
    @State private var musicMoment = UUID()
    @Environment(ProgressStore.self) private var store
    /// The daily tier this solve opened, if it finished the tier before.
    var openedTier: Difficulty? = nil
    var earnedStar = false
    var earnedTierReward = false
    var earnedFullClear = false
    var earnedGalaxy = false
    var earnedStarburst = false
    var earnedMeteorShower = false
    /// Expedition: the star system this solve opened the route to.
    var chartedSystem: Expedition.StarSystem? = nil
    /// Whether that system is in Eternity and the player doesn't have it.
    var chartedSystemNeedsOdyssey = false
    /// Achievements this solve earned.
    var achievements: [AchievementID] = []
    var hasNext = true
    var league: LeagueAttempt? = nil
    /// Whether a league solve counted toward the week.
    var leagueCounted = false
    var leaguePractice = false
    var reference: LeagueScoring.Reference? = nil
    let onNext: () -> Void
    let onHome: () -> Void

    private var isExpedition: Bool { pack.map { Expedition.isExpedition($0.id) } ?? false }

    private var headline: String {
        if earnedVoyage { return "Voyage complete!" }
        if journeyHonors.contains(where: { $0.kind == .prestigeHonor }) { return "Odyssey begins!" }
        if journeyHonors.contains(where: { $0.kind == .cosmosTrophy }) { return "Cosmos explored!" }
        if journeyHonors.contains(where: { $0.kind == .animatedTheme }) { return "Cluster explored!" }
        if journeyHonors.contains(where: { $0.kind == .galaxyTheme }) { return "Galaxy explored!" }
        if finishedPack, let pack, JourneyAnomaly.isAnomaly(pack.id) { return "Anomaly solved!" }
        if finishedPack { return isExpedition ? "Planet explored!" : "Collection complete!" }
        return isDaily ? "Daily complete!" : "Solved!"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            ConfettiView(colors: [session.puzzle.kind.color, session.puzzle.kind.secondaryColor, .white, .yellow], grandeur: grandeur)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            if earnedMeteorShower { MeteorShowerView().ignoresSafeArea() }
            VStack(spacing: 18) {
                PlanetBadge(kind: session.puzzle.kind, size: 72)
                    .padding(.top, 8)
                Text(headline)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if earnedVoyage {
                    Label("+\(ExpeditionCosmos.completionReward) Photons to Vault", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(Theme.hint)
                        .accessibilityIdentifier("completion-voyage-reward")
                } else if finishedPack, let pack {
                    Label(JourneyAnomaly.isAnomaly(pack.id) ? "Hidden destination explored" : isExpedition ? "Every site on \(session.puzzle.kind.planetName)" : "Every level of \(pack.name)",
                          systemImage: "rosette")
                        .font(.headline)
                        .foregroundStyle(session.puzzle.kind.color)
                        .multilineTextAlignment(.center)
                }
                if let honor = journeyHonors.sorted(by: { lhs, rhs in
                    lhs.kind.rarity == rhs.kind.rarity ? lhs.id < rhs.id : lhs.kind.rarity > rhs.kind.rarity
                }).first {
                    Label(honor.name, systemImage: honor.kind.rarity >= 2 ? "rosette" : "diamond.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.mint)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("completion-journey-honor")
                }
                if let attempt = league?.scored {
                    if leagueCounted, let result = store.league.scoredWeek?.day(attempt.day).solved[attempt.challenge.slot] {
                        Text("\((Double(result.score) / Double(LeagueScoring.scale)).formatted(.number.precision(.fractionLength(2)))) points")
                            .font(.title.bold().monospacedDigit()).foregroundStyle(Theme.lineDone)
                            .accessibilityIdentifier("league-score-result")
                        if let ideal = result.reference.moves, let actual = result.meaningfulMoves {
                            Text("Moves \(actual) · Reference \(ideal)").font(.caption)
                        }
                    } else {
                        Text(leaguePractice ? "0 practice points" : "0 ranked points").font(.subheadline)
                    }
                } else if league != nil {
                    Text(leaguePractice
                         ? (leagueCounted ? "Time recorded for local practice. No live rank or reward." : "Local practice only.")
                         : (leagueCounted ? "Your time counts for this week's league."
                            : "League tries count only on their own day, so this one is practice."))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("league-solve-note")
                }
                if let reference, league == nil || league?.scored != nil {
                    Text("Reference \(reference.seconds.clockString)" + (league == nil && (session.hintsUsed > 0 || session.checksUsed > 0) ? " · Assisted" : ""))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                if let chartedSystem {
                    Label("Route charted to the \(chartedSystem.name) system\(chartedSystemNeedsOdyssey ? ", part of Eternity" : "")",
                          systemImage: "location.north.line.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.hint)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("charted-system")
                }
                if earnedMeteorShower {
                    Label("Meteor shower: a week of stars makes a constellation", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("completion-meteor-shower")
                }
                // A week of rewards says more than the day's own, so it takes the line.
                if earnedStarburst {
                    Label("\(DailyRewards.fullClearGroup): seven \(DailyRewards.fullClearRewardPlural.lowercased()) in a row", systemImage: "burst.fill")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("completion-starburst")
                } else if earnedFullClear {
                    Label("\(DailyRewards.fullClearReward): all \(DailyChallenge.tiers.count * DailyChallenge.setSize) today", systemImage: "circle.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .accessibilityIdentifier("completion-full-clear")
                } else if earnedGalaxy {
                    Label("\(DailyRewards.tierRewardGroup): seven \(DailyRewards.tierRewardPlural.lowercased()) in a row", systemImage: "hurricane")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("completion-galaxy")
                } else if earnedTierReward {
                    Label("\(DailyRewards.tierReward) earned", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .accessibilityIdentifier("completion-tier-reward")
                } else if earnedStar {
                    NavigationLink {
                        StreakDetailView(today: DayKey(date: store.now()))
                    } label: {
                        Label("Streak star", systemImage: "star.fill")
                            .font(.headline)
                            .foregroundStyle(.yellow)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Streak star, open day streak")
                    .accessibilityIdentifier("completion-star")
                }
                if let openedTier {
                    Label("\(openedTier.displayName) daily challenges unlocked", systemImage: "lock.open.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.difficultyTint)
                        .accessibilityIdentifier("completion-opened-tier")
                }
                if isNewBest {
                    Label("New best time", systemImage: "trophy.fill")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                }
                if !achievements.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(achievements.prefix(3)) { id in
                            AchievementEarnedRow(achievement: Achievements.info(id))
                        }
                        if achievements.count > 3 {
                            Text("and \(achievements.count - 3) more in Profile")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .accessibilityIdentifier("completion-achievements")
                }
                HStack(spacing: 28) {
                    if session.isTimed { stat("Time", session.effectiveElapsed.clockString) }
                    if let league {
                        stat("Try", "\(league.number)")
                    } else {
                        stat("Hints", "\(session.hintsUsed)")
                    }
                    stat("Level", session.puzzle.difficulty.displayName)
                }
                VStack(spacing: 10) {
                    if hasNext && !isDaily {
                        Button(action: onNext) {
                            Text(isExpedition ? "Next site" : finishedPack ? "Next collection" : pack != nil ? "Next level" : "Next puzzle")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(session.puzzle.kind.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                    }
                    Button(action: onHome) {
                        Text("Back to the universe")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(.top, 6)
            }
            .padding(28)
            .frame(maxWidth: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(session.puzzle.kind.color.opacity(0.5)))
            .padding(24)
        }
        .onAppear { GameMusic.shared.beginAnticipation(musicMoment, grandeur: grandeur, approaching: true) }
        .task {
            try? await Task.sleep(for: .seconds(grandeur.confettiSeconds))
            if !Task.isCancelled { GameMusic.shared.endAnticipation(musicMoment) }
        }
        .onDisappear { GameMusic.shared.endAnticipation(musicMoment) }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .accessibilityElement(children: .combine)
    }
}

/// A short burst of falling confetti, drawn in a single Canvas.
struct ConfettiView: View {
    let colors: [Color]
    var grandeur: FlightGrandeur = .quiet
    @State private var start = Date()
    @State private var running = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Piece {
        let x: Double, delay: Double, speed: Double, spin: Double, size: Double, sway: Double, color: Int
    }

    @State private var pieces: [Piece] = {
        var rng = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))
        return (0..<90).map { _ in
            Piece(x: rng.unit(), delay: rng.unit() * 0.6, speed: 0.25 + rng.unit() * 0.35,
                  spin: rng.unit() * 8 - 4, size: 5 + rng.unit() * 6, sway: rng.unit() * 2 * .pi, color: rng.int(below: 64))
        }
    }()

    var body: some View {
        Group {
            if reduceMotion || !running || scenePhase != .active {
                EmptyView()
            } else {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSince(start)
                    Canvas { ctx, size in
                        for p in pieces.prefix(grandeur.confettiCount) {
                            guard t < grandeur.confettiSeconds else { continue }
                            let life = t - p.delay
                            guard life > 0 else { continue }
                            let y = -20 + life * p.speed * size.height
                            guard y < size.height + 20 else { continue }
                            let x = p.x * size.width + sin(life * 3 + p.sway) * 18
                            var c = ctx
                            c.translateBy(x: x, y: y)
                            c.rotate(by: .radians(life * p.spin))
                            let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)
                            c.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(colors[p.color % colors.count]))
                        }
                    }
                }
                .task {
                    try? await Task.sleep(for: .seconds(grandeur.confettiSeconds))
                    if !Task.isCancelled { running = false }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { running = false } }
        .onChange(of: reduceMotion) { _, reduced in if reduced { running = false } }
    }
}
