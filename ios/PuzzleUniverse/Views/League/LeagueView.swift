import PuzzleCore
import SwiftUI

extension League {
    var symbol: String {
        switch self {
        case .asteroid: "circle.hexagongrid.fill"
        case .comet: "sparkle"
        case .moon: "moon.fill"
        case .planet: "globe.europe.africa.fill"
        case .magnetar: "bolt.fill"
        case .pulsar: "dot.radiowaves.left.and.right"
        case .quasar: "rays"
        case .singularity: "smallcircle.filled.circle.fill"
        case .protostar: "sparkle"
        case .hypergiant: "sun.max.fill"
        }
    }

    var color: Color {
        switch self {
        case .asteroid: Color(red: 0.62, green: 0.58, blue: 0.54)
        case .comet: Color(red: 0.45, green: 0.80, blue: 1.0)
        case .moon: Color(red: 0.82, green: 0.84, blue: 0.95)
        case .planet: Color(red: 0.40, green: 0.85, blue: 0.62)
        case .magnetar: Color(red: 1.0, green: 0.78, blue: 0.35)
        case .pulsar: Color(red: 1.0, green: 0.50, blue: 0.70)
        case .quasar: Color(red: 0.70, green: 0.55, blue: 1.0)
        case .singularity: Color(red: 0.95, green: 0.95, blue: 1.0)
        case .protostar: Color(red: 1.0, green: 0.58, blue: 0.30)
        case .hypergiant: Color(red: 0.48, green: 0.74, blue: 1.0)
        }
    }
}

/// The League tab: today's league puzzle, this week's standings and the ladder. League play
/// starts only here, so a player always knows when a solve counts (and that it has no Hint or
/// Check). Everything shown comes from `LeagueState` and the seeded field in PuzzleCore.
struct LeagueView: View {
    let today: DayKey
    @Environment(CanonicalSoloAuthority.self) private var authority: CanonicalSoloAuthority?
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(FlightDeck.self) private var deck
    @Environment(\.shoulderHUD) private var shoulderHUD
    /// Where the week's result shows its league, for the promotion flight to land on.
    @State private var resultEmblem: CGRect?
    @State private var isOnScreen = false
    /// Whether a promotion flight from this screen is in the air.
    @State private var isFlying = false
    /// This week's rivals, built off the main thread (each day's reference needs its puzzle).
    @State private var field: [LeagueRival] = []
    @State private var fieldKey = ""
    /// Bumped at local midnight so an open League screen moves on to the new day by itself.
    @State private var midnightTick = 0
    /// True while a new try is being started, so a second tap can't spend another try.
    @State private var starting = false

    /// The real day: `today` only refreshes when the app comes back, so an app left
    /// open past midnight would otherwise show yesterday's round.
    private var day: DayKey { authority != nil ? store.currentLeagueDay : max(today, store.currentGameDay) }

    var body: some View {
        let state = { var snapshot = store.league; snapshot.join(today: day); return snapshot }()
        let _ = midnightTick
        let _ = store.clockRevision // dev mode's time skips move the day
        let today = day
        let week = state.week ?? LeagueWeek(containing: today)
        let version = state.rulesVersion
        TabScreen {
            TabHeader(title: "League", subtitle: subtitle(week))
            if let result = state.unseenResult {
                // Until its flight hides the screen, a promotion still shows the league it leaves.
                ResultCard(result: result, shown: authority == nil && state.promotionToFly == result ? result.league : result.next,
                           canonical: authority != nil,
                           // While a journey carries the screen, keep the place it lands back in.
                           emblemFrame: Binding(get: { resultEmblem }, set: { if deck.flight?.journey != true { resultEmblem = $0 } })) {
                    acknowledge(result)
                }
            }
            if authority != nil, let expired = store.latestLeagueNoContest {
                Text("Week of \(expired.monday.description): No contest · Game Center ranking expired. No rank or reward.")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("canonical-league-no-contest")
            }
            LeagueCard(league: state.league, version: version, joined: state.hasJoined, canonical: authority != nil)
            if store.leagueRankPending {
                Text("Previous League result awaiting verification. Solo play remains available.")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("canonical-league-rank-pending")
            } else {
                RoundCard(state: state, today: today, starting: starting, start: start, resume: { play(.league($0)) })
            }
            if state.hasJoined, authority == nil {
                StandingsCard(state: state, week: week, today: today, field: fieldKey == key(week, state.league, version) ? field : nil)
            }
            if let authority {
                Text(authority.leaguePublicationStatus)
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("canonical-league-publication-status")
                if state.needsVerifiedRank(today: today) {
                    Text("Waiting for verified weekly settlement. Rewards are pending.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            LadderCard(current: state.hasJoined ? state.league : nil, version: version)
            DisclosureGroup("League rules") {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Weekly score = daily best times; missed day = \(LeagueRules.dayCapSeconds.clockString).")
                    Text(authority != nil ? "Free puzzles. No Hint or Check. New board each try. Finish by midnight UTC." : "Free puzzles. No Hint or Check. New board each try. Finish by midnight.")
                    Text(authority != nil ? "Week ends Sunday at midnight UTC." : "Week ends Sunday at midnight.")
                }.font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
        .shoulderReadout(ShoulderReadout(text: "\(max(1, day.days(to: week.sunday) + 1))d", symbol: "calendar",
                                         label: "League week ends in \(max(1, day.days(to: week.sunday) + 1)) days"))
        .onAppear {
            isOnScreen = true
            flyIfPromoted()
        }
        .onDisappear { isOnScreen = false }
        .onChange(of: deck.isActive) { _, active in if active { flyIfPromoted() } }
        .onChange(of: store.leagueFlightCue) { flyIfPromoted() }
        .onChange(of: store.league.promotionToFly?.week) { flyIfPromoted() }
        .task(id: day) {
            guard authority == nil else { return }
            LeagueGameCenter.authenticate()
            await store.settleLeague(today: day)
            // Redraw at midnight: `day` then changes, and this task runs again for the new day.
            let wait = day.offset(by: 1).date().timeIntervalSince(store.now())
            try? await Task.sleep(for: .seconds(max(1, wait + 1)))
            if !Task.isCancelled { midnightTick += 1 }
        }
        .task(id: key(week, state.league, version) + "-\(state.hasJoined)") {
            guard authority == nil, state.hasJoined else { return }
            let league = state.league
            let built = await Task.detached(priority: .userInitiated) {
                LeagueField.rivals(week: week, league: league, version: version)
            }.value
            guard !Task.isCancelled else { return }
            field = built
            fieldKey = key(week, league, version)
        }
    }

    private func key(_ week: LeagueWeek, _ league: League, _ version: LeagueRulesVersion) -> String { "\(week)-\(league.rawValue)-\(version.rawValue)" }

    private func subtitle(_ week: LeagueWeek) -> String {
        let left = day.days(to: week.sunday)
        let ends = left <= 0 ? "Ends tonight" : left == 1 ? "Ends tomorrow night" : "Ends in \(left + 1) days"
        let weekName = "Week of \(week.monday.date().formatted(.dateTime.month(.abbreviated).day()))"
        return shoulderHUD ? weekName : "\(weekName) · \(ends)"
    }

    /// Opens the next try's board, hidden behind Start. Nothing is spent until the player taps
    /// Start there, which also gives up any try under way. Settles first in case midnight passed
    /// since the screen was drawn.
    private func start() {
        guard !starting else { return }
        starting = true
        let now = day
        Task {
            defer { starting = false }
            // A save switch meanwhile (dev mode on or off) ends this tap: its day was the old save's.
            if let authority {
                guard await authority.perform(.refresh, in: store) else { return }
            } else {
                guard await store.settleLeague(today: now) else { return }
            }
            guard let attempt = store.nextLeagueAttempt(today: store.currentLeagueDay) else { return }
            play(.league(attempt))
        }
    }

    /// What tapping Onward on a week's result feels like. A climb was already felt when its
    /// flight landed (`promoted`); a drop is felt here; staying is navigation and plays nothing.
    nonisolated static func haptic(for outcome: LeagueResult.Outcome) -> HapticEvent? {
        switch outcome {
        case .down: .relegated
        case .up, .stay: nil
        }
    }

    // MARK: The promotion flight

    /// A week that ended in promotion flies the player through space from the old league's body
    /// to the new one, the first time its result shows (and when dev mode replays one), and
    /// stays on the arrival until the player taps; a tap before then skips to it. The first
    /// promotion to a league is a journey. Reduce Motion gets a cross-fade inside `SpaceFlightView`.
    private func flyIfPromoted() {
        guard authority == nil, deck.isActive, isOnScreen, !isFlying, !store.flightsHeld else { return }
        if let from = store.takeLeagueFlightReplay(), let to = from.up {
            fly(from: from, to: to, subtitle: "A replay from dev mode", landing: nil,
                journey: store.isFirstJourney(to: ProgressStore.journeyKey(league: to), replay: true), onHidden: {})
            return
        }
        guard let result = store.league.promotionToFly else { return }
        let generation = store.saveGeneration
        Task {
            // Let the screen settle first, so the flight lifts off from the result as it shows.
            try? await Task.sleep(for: .seconds(0.6))
            guard deck.isActive, isOnScreen, !isFlying, !store.flightsHeld, store.saveGeneration == generation,
                  store.league.promotionToFly == result else { return }
            // The emblem draws its body a quarter larger than its frame (`LeagueEmblem`).
            let landing = resultEmblem.map { $0.insetBy(dx: -$0.width / 8, dy: -$0.height / 8) }
            // The first promotion to a league is a journey: the whole screen flies into space.
            let key = ProgressStore.journeyKey(league: result.next)
            let journey = store.isFirstJourney(to: key)
            fly(from: result.league, to: result.next,
                subtitle: "You finished \(ordinal(result.rank)) in \(result.league.displayName)", landing: landing,
                journey: journey) {
                // Hidden behind the flight, the result changes to the new league's body.
                store.markLeaguePromotionFlown(result, generation: generation)
                if journey, store.saveGeneration == generation { store.markJourneyFlown(key) }
            }
        }
    }

    /// Higher leagues fly grander: Comet is the first step up, the top league the last.
    static func grandeur(to league: League) -> FlightGrandeur {
        FlightGrandeur.promotion(league)
    }

    /// What landing in `league` feels like.
    static func arrival(to league: League) -> HapticEvent { grandeur(to: league).isGrand ? .promotedGrand : .promoted }

    private func fly(from: League, to: League, subtitle: String, landing: CGRect?, journey: Bool, onHidden: @escaping () -> Void) {
        isFlying = true
        let generation = store.saveGeneration
        // Drawn as `LeagueEmblem` draws them, so nothing changes as the flight lands.
        deck.fly(SpaceFlight(route: .travel(from: FlightBody { LeagueBody(league: from, size: $0) },
                                            to: FlightBody { LeagueBody(league: to, size: $0) }),
                             title: "Promoted to \(to.displayName)", subtitle: subtitle,
                             grandeur: Self.grandeur(to: to), journey: journey,
                             // The arrival stays on screen until the player taps.
                             waitsForTap: true,
                             departure: journey ? .voyage : .launch, arrival: Self.arrival(to: to),
                             onHidden: onHidden,
                             onFinish: {
                                 isFlying = false
                                 // Let the deck finish updating its current flight before trying
                                 // the next pending promotion.
                                 Task { @MainActor in
                                     guard store.saveGeneration == generation else { return }
                                     flyIfPromoted()
                                 }
                             }), from: landing)
    }

    /// Feeling the week's outcome is the player's own tap, never a surprise on opening League.
    private func acknowledge(_ result: LeagueResult) {
        if let authority {
            Task {
                guard await authority.perform(.acknowledgeLeague(expected: result.week), in: store) else { return }
                if result.outcome == .up {
                    Haptics.shared.play(Self.arrival(to: result.next), grandeur: Self.grandeur(to: result.next))
                } else if let event = Self.haptic(for: result.outcome) { Haptics.shared.play(event) }
            }
            return
        }
        // Onward tapped before the flight took off: the climb is still felt, once.
        if store.league.promotionToFly == result {
            store.markLeaguePromotionFlown(result, generation: store.saveGeneration)
            Haptics.shared.play(Self.arrival(to: result.next), grandeur: Self.grandeur(to: result.next))
        }
        store.acknowledgeLeagueResult()
        if let event = Self.haptic(for: result.outcome) { Haptics.shared.play(event) }
    }
}

private struct ResultCard: View {
    let result: LeagueResult
    /// The league whose body the card shows.
    let shown: League
    let canonical: Bool
    @Binding var emblemFrame: CGRect?
    let onDone: () -> Void

    private var headline: String {
        if result.leftLeague == true { return "Out of the league" }
        return switch result.outcome {
        case .up: "Up to \(result.next.displayName)!"
        case .down: "Down to \(result.next.displayName)"
        case .stay: "Staying in \(result.next.displayName)"
        }
    }

    private var detail: String {
        if result.leftLeague == true { return "No completed League puzzle last week. Complete one to rejoin Asteroid." }
        if let population = result.rankedPopulation {
            return "Finished \(ordinal(result.rank)) of \(population) in \(result.league.displayName) · \(result.seconds.clockString)."
        }
        if canonical { return "No completed League puzzle that week." }
        return "You finished \(ordinal(result.rank)) of \(LeagueRules.groupSize) in \(result.league.displayName), with \(result.seconds.clockString) in all."
    }

    var body: some View {
        Panel(tint: result.next.color) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    LeagueEmblem(league: shown, size: 44)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { emblemFrame = $0 }
                        .onDisappear { emblemFrame = nil }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last week")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(headline)
                            .font(.title3.bold())
                    }
                }
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                if let reward = result.photonReward, reward > 0 {
                    Label("+\(reward) Photons to Vault", systemImage: "sun.max.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.hint)
                        .accessibilityIdentifier("league-photon-reward")
                }
                Button(action: onDone) {
                    Text("Onward")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(result.next.color.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("league-result-done")
            }
        }
        .accessibilityIdentifier("league-result")
    }
}

private struct LeagueCard: View {
    let league: League
    let version: LeagueRulesVersion
    let joined: Bool
    let canonical: Bool

    var body: some View {
        let bands = LeagueRules.bands(in: league, version: version)
        let tries = version.tries(in: league)
        Panel(tint: league.color) {
            HStack(spacing: 14) {
                LeagueEmblem(league: league, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(league.displayName)
                        .font(.title2.bold())
                    Text(joined ? movement(bands) : "Complete a League puzzle to join Asteroid.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(version.difficulty(in: league).displayName) · \(tries) \(tries == 1 ? "try" : "tries") a day")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(league.color)
                    if joined {
                        Text("\(LeagueState.basePhotonReward(in: league)) extra Core capacity")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("league-current")
    }

    private func movement(_ bands: (up: Int, stay: Int, down: Int)) -> String {
        if canonical {
            let count = Double(version.order.count)
            let rank = Double(version.rank(league))
            let up = ((count - rank) / count).formatted(.percent.precision(.fractionLength(0...1)))
            let down = ((rank - 1) / count).formatted(.percent.precision(.fractionLength(0...1)))
            if rank == count { return "Slowest \(down) drop; others stay." }
            if rank == 1 { return "Fastest \(up) move up." }
            return "Fastest \(up) move up; slowest \(down) drop."
        }
        if bands.up == 0 { return "The top league. The fastest \(bands.stay) stay; the rest drop." }
        if bands.down == 0 { return "The fastest \(bands.up) of \(LeagueRules.groupSize) move up each week." }
        return "The fastest \(bands.up) move up and the slowest \(bands.down) drop each week."
    }
}

private struct RoundCard: View {
    @Environment(ProgressStore.self) private var store
    let state: LeagueState
    let today: DayKey
    /// A new try is being started: its buttons wait.
    let starting: Bool
    let start: () -> Void
    let resume: (LeagueAttempt) -> Void

    var body: some View {
        let kind = LeagueRound.kind(on: today)
        let day = state.day(today)
        let left = state.triesLeft(today: today)
        let open = state.openAttempt(today: today)
        Panel(tint: kind.color) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    PlanetDot(kind: kind, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.difficulty.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        Text(kind.displayName)
                            .font(.headline)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(day.bestSeconds?.clockString ?? "–")
                            .font(.title3.bold().monospacedDigit())
                        Text("Best today")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .accessibilityElement(children: .combine)
                }
                if let open, store.leagueTryStarted(open) {
                    RunningClock(attempt: open, tries: tries(left))
                } else {
                    Text(status(day: day, left: left, open: open))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let open {
                    primary("Continue try \(open.number)", color: kind.color, id: "league-continue") { resume(open) }
                        .disabled(starting)
                    if left > 0 {
                        secondary("Start a new try instead", id: "league-new-try", action: start)
                            .disabled(starting)
                    }
                } else if left > 0 {
                    primary(day.bestSeconds == nil ? "Play" : "Try again for a faster time", color: kind.color,
                            id: "league-play", action: start)
                        .disabled(starting)
                }
            }
        }
    }

    private func tries(_ left: Int) -> String {
        "\(left) of \(state.triesPerDay) \(state.triesPerDay == 1 ? "try" : "tries") left"
    }

    private func status(day: LeagueDay, left: Int, open: LeagueAttempt?) -> String {
        let tries = tries(left)
        // A board opened but not yet started: its clock waits for Start.
        if open != nil { return "Not started yet · \(tries)" }
        if left == 0 {
            return "No tries left · Next puzzle at midnight"
        }
        return "\(tries) · No Hint or Check"
    }

    private func primary(_ title: String, color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }

    private func secondary(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }
}

/// The try under way, ticking: a league try runs on the real clock from Start, so it keeps
/// going while the player is away from the board.
private struct RunningClock: View {
    @Environment(ProgressStore.self) private var store
    let attempt: LeagueAttempt
    let tries: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = store.clockRevision // dev mode's time skips
            let seconds = store.leagueElapsed(attempt) ?? 0
            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .foregroundStyle(Theme.hint)
                    .accessibilityHidden(true)
                Text(seconds.clockString)
                    .font(.title3.bold().monospacedDigit())
                    .contentTransition(.numericText())
                Text("Clock running · \(tries)")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Clock running, \(seconds.clockString). \(tries)")
            .accessibilityIdentifier("league-clock")
        }
    }
}

private struct StandingsCard: View {
    let state: LeagueState
    let week: LeagueWeek
    let today: DayKey
    /// Nil while the rivals are still being built.
    let field: [LeagueRival]?

    private struct Row: Identifiable {
        let rank: Int
        let name: String
        let seconds: Double
        let isPlayer: Bool
        var id: Int { rank }
    }

    var body: some View {
        let first = state.firstDay(of: week)
        let counted = state.countedDays(today: today)
        let days = counted - first
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "This week")
            if days <= 0 {
                note("Standings start once you've played today's puzzle.")
            } else if let field {
                let standings = rows(field: field, first: first, counted: counted)
                let player = standings.first { $0.isPlayer }
                if let player {
                    Text("You're \(ordinal(player.rank)) of \(LeagueRules.groupSize), on \(player.seconds.clockString) over \(days) \(days == 1 ? "day" : "days").")
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("league-rank")
                }
                VStack(spacing: 0) {
                    ForEach(window(standings, around: player?.rank ?? 1)) { row in
                        rowView(row)
                    }
                }
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Everyone's total over the days that count so far, fastest first; the player wins ties.
    /// Without a solve yet the player is last, as settling the week would place them.
    private func rows(field: [LeagueRival], first: Int, counted: Int) -> [Row] {
        let mine = state.weekSeconds(week, from: first, throughDay: counted)
        let solved = week.days.prefix(counted).dropFirst(first).contains { state.day($0).bestSeconds != nil }
        var entries = field.map { (name: $0.name, seconds: $0.seconds(from: first, throughDay: counted), isPlayer: false) }
        entries.sort { $0.seconds < $1.seconds }
        let place = solved ? (entries.firstIndex(where: { $0.seconds >= mine }) ?? entries.count) : entries.count
        entries.insert((name: "You", seconds: mine, isPlayer: true), at: place)
        return entries.enumerated().map { Row(rank: $0.offset + 1, name: $0.element.name, seconds: $0.element.seconds, isPlayer: $0.element.isPlayer) }
    }

    /// Seven rows around the player.
    private func window(_ rows: [Row], around rank: Int) -> [Row] {
        let low = min(max(1, rank - 3), max(1, rows.count - 6))
        return Array(rows.filter { $0.rank >= low }.prefix(7))
    }

    private func rowView(_ row: Row) -> some View {
        let bands = LeagueRules.bands(in: state.league, version: state.rulesVersion)
        let zone: Color? = row.rank <= bands.up ? Theme.lineDone : row.rank > bands.up + bands.stay ? Theme.conflict : nil
        return HStack(spacing: 10) {
            Text("\(row.rank)")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(zone ?? .white.opacity(0.7))
                .frame(width: 34, alignment: .trailing)
            Image(systemName: zone == Theme.lineDone ? "arrow.up" : zone == nil ? "minus" : "arrow.down")
                .font(.caption2.weight(.bold))
                .foregroundStyle(zone ?? .white.opacity(0.4))
                .accessibilityHidden(true)
            Text(row.name)
                .font(.subheadline.weight(row.isPlayer ? .bold : .regular))
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(row.seconds.clockString)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(row.isPlayer ? state.league.color.opacity(0.18) : .clear)
        .accessibilityElement(children: .combine)
    }
}

private struct LadderCard: View {
    let current: League?
    let version: LeagueRulesVersion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "The ladder")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: version == .expanded ? 5 : 4), spacing: 8) {
                ForEach(version.order) { league in
                    VStack(spacing: 6) {
                        LeagueEmblem(league: league, size: 34)
                            .opacity(current.map { version.rank(league) <= version.rank($0) } == true ? 1 : 0.45)
                        Text(league.displayName)
                            .font(.caption2.weight(league == current ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .cosmicCard(league.color, radius: 14, emphasis: league == current ? 1.4 : 0.5)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(league.displayName), \(version.difficulty(in: league).displayName)\(league == current ? ", your league" : "")")
                }
            }
        }
    }
}

/// A league's body, drawn a little larger than its frame so its glow reaches past the edge.
struct LeagueEmblem: View {
    let league: League
    var size: CGFloat = 44

    var body: some View {
        LeagueBody(league: league, size: size * 1.25)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private func ordinal(_ n: Int) -> String {
    let suffix: String
    switch (n % 10, n % 100) {
    case (_, 11...13): suffix = "th"
    case (1, _): suffix = "st"
    case (2, _): suffix = "nd"
    case (3, _): suffix = "rd"
    default: suffix = "th"
    }
    return "\(n)\(suffix)"
}
