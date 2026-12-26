import PuzzleCore
import SwiftUI

/// A day's daily ladder, one level at a time: five levels to choose from, and the chosen level's
/// five puzzles in orbit around its own body, a moon, a sun and so on, which counts them (see
/// `DailyOrbit`, `LevelBody`). The screen keeps the same shape whether a level is untouched, half
/// done, cleared or still locked.
///
/// The first level is open; each later one opens once the level before it is cleared that day, or
/// right away once the player has mastered the level before (cleared it three days in a row).
/// Puzzles in the Plus levels (Galactic, Cosmic) open with Plus, or one at a time with tokens or
/// an ad (`AdUnlockView`).
struct DailyLadder: View {
    let day: DayKey
    @Environment(ProgressStore.self) private var store
    @Environment(\.adaptiveNavigation) private var navigation
    @Environment(Purchases.self) private var purchases
    /// The level on show. It stays put when its fifth puzzle is solved, so the player sees it
    /// cleared and moves on themselves.
    @State private var chosen: Difficulty?
    @State private var showPlus = false
    @Environment(FlightDeck.self) private var deck
    @State private var isOnScreen = false
    @State private var pendingFlight: Task<Void, Never>?
    /// The day on show as it is now: a flight outlives the view value that started it, and midnight
    /// can pass meanwhile.
    @State private var shownDay: DayKey?
    /// Where the level's body sits, for a flight to leave from and land on. Nil in the plain list.
    @State private var middle: CGRect?
    /// False while a flight brings in a new level; then its planets settle into their places.
    @State private var settled = true

    var body: some View {
        let level = chosen ?? store.currentDailyTier(day)
        // Worked out once for all five: which levels are open looks through the player's history.
        let open = store.openDailyTiers(day)
        let states = DailyChallenge.tiers.map { LevelState($0, day: day, open: open, store: store, purchases: purchases) }
        let state = states[DailyChallenge.tiers.firstIndex(of: level) ?? 0]
        let arrangement = navigation.isSide ? AnyLayout(PaneLayout(navigation: navigation, daily: true)) : AnyLayout(VStackLayout(spacing: 14))
        arrangement {
            LevelPicker(states: states, state: state) { pick($0) }
            LevelOrbit(day: day, state: state, settled: settled) { frame in
                // While a journey carries the screen, its frame moves with it: keep the place it
                // will land back in.
                guard deck.flight?.journey != true else { return }
                middle = frame
                if isFlying { deck.place = frame }
            }
            LevelFooter(day: day, state: state, open: open, showPlus: $showPlus) { pick($0) }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        // A completed drag must win over a child planet Button. The previous
        // simultaneous gesture let the button also open and pay for its puzzle.
        .highPriorityGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in swipeDifficulty(from: level, translation: value.translation) }
        )
        .onAppear {
            isOnScreen = true
            shownDay = day
            if chosen == nil { chosen = store.currentDailyTier(day) }
            flyIfCleared()
        }
        .onDisappear { isOnScreen = false; stopFlight() }
        .onChange(of: deck.isActive) { _, active in
            if active { flyIfCleared() } else if isFlying || pendingFlight != nil {
                stopFlight()
                chosen = store.currentDailyTier(day)
            }
        }
        .onChange(of: store.levelClearCue) { flyIfCleared() }
        .onChange(of: store.dailyPreclearedTiers(day)) { previous, current in
            // Entitlements can load after the first render. Only advance a newly
            // pre-cleared selection; a player can still navigate back voluntarily.
            if let chosen, current.subtracting(previous).contains(chosen) {
                self.chosen = store.currentDailyTier(day)
            } else if chosen == nil {
                chosen = store.currentDailyTier(day)
            }
        }
        .onChange(of: day) {
            stopFlight()
            shownDay = day
            chosen = store.currentDailyTier(day)
        }
        .sheet(isPresented: $showPlus) {
            OdysseyView(reason: "Eternity or Infinity unlocks the extra daily puzzles after clearing your five.")
                .presentationBackground(.ultraThinMaterial)
        }
    }

    // MARK: The flight to the next level

    /// Whether the flight in the air is this ladder's.
    @State private var isFlying = false

    /// A level cleared in the game the player just came back from: shows it done for a moment,
    /// then flies on to the next one. It plays once, however the player got back here.
    private func flyIfCleared() {
        guard deck.isActive, isOnScreen, let clear = store.levelClear, clear.day == day else { return }
        chosen = clear.level
        pendingFlight?.cancel()
        pendingFlight = Task {
            // The game is still sliding away, and the last planet lighting up is worth a look.
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled, deck.isActive, isOnScreen, shownDay == clear.day, store.takeLevelClear(clear) else { return }
            pendingFlight = nil
            fly(clear)
        }
    }

    private func stopFlight() {
        pendingFlight?.cancel()
        pendingFlight = nil
        if isFlying { deck.cancel() }
        isFlying = false
        settled = true
    }

    private func fly(_ clear: ProgressStore.LevelClear) {
        if isFlying { deck.cancel() }
        isFlying = true
        let land = {
            isFlying = false
            settled = true
        }
        // The first flight to a level, or to all five together, is a journey: the whole screen
        // flies into space and back. Later ones are the ordinary flight.
        let key = ProgressStore.journeyKey(daily: clear.next)
        // All five gathered is a journey only when every level is cleared, not when the ladder
        // simply ends with some left below.
        let everyLevel = clear.next != nil || DailyChallenge.tiers.allSatisfy { store.dailyProgressionCleared(day, tier: $0) }
        let journey = everyLevel && store.isFirstJourney(to: key, replay: clear.isReplay)
        let flown = {
            if journey, !clear.isReplay { store.markJourneyFlown(key) }
        }
        guard let next = clear.next else {
            let others = DailyChallenge.tiers.filter { $0 != clear.level }.map { Self.flightBody($0) }
            let all = DailyChallenge.tiers.allSatisfy { store.dailyProgressionCleared(day, tier: $0) }
            deck.fly(SpaceFlight(route: .gather(Self.flightBody(clear.level), with: others),
                                 title: all ? "Every level cleared" : "\(clear.level.displayName) cleared",
                                 subtitle: "\(store.dailyStardustCount(day)) Stardust earned",
                                 grandeur: all ? FlightGrandeur(1) : .difficulty(clear.level), journey: journey,
                                 departure: journey ? .voyage : .gather, arrival: all || FlightGrandeur.difficulty(clear.level).isGrand ? .arriveGrand : .arrive,
                                 onHidden: flown, onFinish: land), from: middle)
            return
        }
        // Higher levels fly grander: Solar is the first step up, Cosmic the last.
        let grandeur = FlightGrandeur.difficulty(next)
        // Without Infinity the top levels arrive locked: tokens or an ad open their puzzles.
        deck.fly(SpaceFlight(route: .travel(from: Self.flightBody(clear.level), to: Self.flightBody(next)),
                             title: next.displayName,
                             subtitle: "\(DailyChallenge.setSize) new puzzles",
                             grandeur: grandeur, journey: journey,
                             departure: journey ? .voyage : .launch, arrival: grandeur.isGrand ? .arriveGrand : .arrive,
                             onHidden: {
                                 flown()
                                 guard shownDay == clear.day, isOnScreen else { return }
                                 settled = false
                                 chosen = next
                             }, onFinish: land), from: middle)
    }

    private static func flightBody(_ level: Difficulty, locked: Bool = false) -> FlightBody {
        FlightBody { size in
            LevelBody(level: level, size: size, glow: locked ? 0 : 1)
                .opacity(locked ? OrbitMiddle.lockedOpacity : 1)
        }
    }

    /// Only an intentional horizontal drag changes selection; ordinary vertical scrolling,
    /// taps and the automatic clear flight remain independent. Locked tiers are inspectable
    /// via the same navigation as the picker, but can never admit a puzzle from here.
    private func swipeDifficulty(from level: Difficulty, translation: CGSize) {
        guard isOnScreen, shownDay == day, !isFlying, pendingFlight == nil,
              abs(translation.width) >= 48,
              abs(translation.width) > abs(translation.height) * 1.35,
              let index = DailyChallenge.tiers.firstIndex(of: level) else { return }
        let target = index + (translation.width < 0 ? 1 : -1)
        guard DailyChallenge.tiers.indices.contains(target) else { return }
        pick(DailyChallenge.tiers[target])
    }

    /// Looking at another level is navigation: no haptic. Its body rises as the last one sets, or
    /// fades in with Reduce Motion.
    private func pick(_ level: Difficulty) {
        withAnimation(.easeInOut(duration: 0.35)) { chosen = level }
    }
}

/// How one level of a day stands for the player.
private struct LevelState: Identifiable {
    let level: Difficulty
    let kinds: [PuzzleKind]
    let solved: Set<PuzzleKind>
    let precleared: Bool
    let preclearEarned: Bool
    let isOpen: Bool
    /// Its extras can be played, so they show once it's cleared.
    let hasExtras: Bool

    @MainActor
    init(_ level: Difficulty, day: DayKey, open: [Difficulty], store: ProgressStore, purchases: Purchases) {
        self.level = level
        kinds = store.dailyKinds(day, tier: level)
        solved = store.dailyCompleted(day, tier: level).intersection(kinds)
        precleared = store.dailyPreclearedTiers(day).contains(level)
        preclearEarned = store.dailyPreclearEarned(day, tier: level)
        isOpen = open.contains(level)
        let policy = purchases.policy(for: store)
        hasExtras = policy.access(to: .dailyExtras).isPlayable
    }

    var id: Difficulty { level }
    /// Closed until the preceding level is earned.
    var looksLocked: Bool { !isOpen }
    var isCleared: Bool { precleared || solved.count == kinds.count }
    var completed: Set<PuzzleKind> { precleared ? Set(kinds) : solved }
    var hasUntimed: Bool { precleared && solved.count < kinds.count }

    var spoken: String {
        if !isOpen { return "locked" }
        if hasUntimed { return "pre-cleared, \(preclearEarned ? "Stardust earned" : "solve one to earn Stardust"), \(solved.count) of \(kinds.count) solved for records" }
        if isCleared { return "cleared" }
        return "\(solved.count) of \(kinds.count) solved"
    }
}

private let infinityGold = Color(red: 1.0, green: 0.80, blue: 0.36)

// MARK: Choosing a level

/// The five levels side by side, using the same celestial bodies as the orbit.
private struct LevelPicker: View {
    let states: [LevelState]
    /// The level on show.
    let state: LevelState
    let pick: (Difficulty) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Five words side by side can't grow this far, so one level shows and a menu has the rest.
            Menu {
                ForEach(states) { item in
                    Button("\(item.level.displayName), \(item.spoken)") { pick(item.level) }
                }
            } label: {
                HStack(spacing: 10) {
                    LevelBody(level: state.level, size: 28, glow: state.isOpen ? 0.7 : 0.15)
                    Text(state.level.displayName).font(.headline)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down").font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.panelStroke))
            }
            .accessibilityLabel("Level: \(state.level.displayName), \(state.spoken)")
            .accessibilityIdentifier("daily-levels")
        } else {
            HStack(spacing: 2) {
                ForEach(states) { item in
                    LevelButton(state: item, isChosen: item.level == state.level) { pick(item.level) }
                }
            }
            .padding(4)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
        }
    }
}

private struct LevelButton: View {
    let state: LevelState
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                // Same moon, sun, star, galaxy and cosmic window as the
                // central orbit, not a generic difficulty meter. The lock or
                // completion badge stays separate from the centered emblem.
                ZStack(alignment: .trailing) {
                    LevelBody(level: state.level, size: 24, glow: state.isOpen ? 0.65 : 0.15)
                        .frame(maxWidth: .infinity)
                    if state.isOpen && state.isCleared {
                        Image(systemName: state.hasUntimed ? "forward.end.circle.fill" : "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, state.hasUntimed ? infinityGold : .green)
                    } else if !state.isOpen {
                        Image(systemName: "lock.fill")
                    }
                }
                .font(.system(size: 9, weight: .bold))
                .frame(height: 25)
                Text(state.level.displayName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .opacity(state.isOpen || isChosen ? 1 : 0.6)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if isChosen {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.difficultyTint.opacity(0.28))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.difficultyTint.opacity(0.7)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(state.level.displayName), \(state.spoken)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("daily-level-\(state.level.rawValue)")
    }
}

// MARK: Five in orbit

/// A level's five puzzles around its body. At accessibility text sizes, where names need the
/// whole width, they become a plain list.
private struct LevelOrbit: View {
    let day: DayKey
    let state: LevelState
    /// Whether the planets are in their places; false holds them back until a flight lands.
    let settled: Bool
    /// Reports where the body in the middle sits on screen, or nil when there is none.
    let onMiddle: (CGRect?) -> Void
    @Environment(\.playGame) private var play
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var scaledBody: CGFloat = 80
    /// Grows with the text, up to what the narrowest phone has room for.
    private var bodySize: CGFloat { fit.body.map { CGFloat($0) } ?? min(scaledBody, 100) }
    /// Bigger on tall screens, which have the room.
    private var fit: DailyOrbit.Fit {
        DailyOrbit.Fit(width: width, room: room, sharing: state.isOpen && state.isCleared && state.hasExtras)
    }
    /// The height of the page around the orbit.
    @Environment(\.pageRoom) private var room
    @State private var width: CGFloat = 0

    var body: some View {
        let level = state.level
        if typeSize.isAccessibilitySize || state.kinds.count != DailyChallenge.setSize {
            Group {
                if state.isOpen { list }
            }
            .onAppear { onMiddle(nil) }
        } else {
            // Each place in the orbit is a fixed `ZStack`, so a change of level swaps what's in it
            // while the orbit itself stays put.
            OrbitLayout(sun: bodySize, fit: fit) {
                OrbitRing(colors: state.kinds.map { state.isOpen && state.completed.contains($0) ? $0.color : nil })
                    .accessibilityHidden(true)
                ZStack {
                    OrbitMiddle(state: state, size: bodySize)
                        .id(level)
                        .transition(reduceMotion ? .opacity : .riseAndSet)
                }
                .frame(width: bodySize, height: bodySize)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onMiddle($0) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(level.displayName): \(state.spoken)")
                .accessibilityAddTraits(.isHeader)
                .accessibilitySortPriority(Double(DailyChallenge.setSize + 1))
                ForEach(Array(state.kinds.enumerated()), id: \.offset) { index, kind in
                    ZStack(alignment: .top) {
                        if state.isOpen {
                            DailyPlanet(kind: kind, level: level, done: state.solved.contains(kind), precleared: state.precleared && !state.solved.contains(kind), size: fit.planet) {
                                play(.daily(kind, day, tier: level))
                            }
                            // Clockwise from the top, after the middle.
                            .accessibilitySortPriority(Double(DailyChallenge.setSize - index))
                            .id("\(level.rawValue)-\(kind.rawValue)")
                            .transition(.opacity)
                        } else {
                            // What's waiting stays a surprise; the footer says what opens it.
                            UnlitPlanet(size: fit.planet).accessibilityHidden(true)
                                .transition(.opacity)
                        }
                    }
                    .scaleEffect(settled ? 1 : 0.3)
                    .opacity(settled ? 1 : 0)
                    .animation(settled && !reduceMotion ? Animation.spring(response: 0.5, dampingFraction: 0.65).delay(Double(index) * 0.07) : nil,
                               value: settled)
                }
            }
            .frame(maxWidth: OrbitLayout.maxWidth)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityElement(children: .contain)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.spoken)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityAddTraits(.isHeader)
            ForEach(state.kinds) { kind in
                DailyRow(kind: kind, level: state.level, done: state.solved.contains(kind), precleared: state.precleared && !state.solved.contains(kind)) {
                    play(.daily(kind, day, tier: state.level))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension AnyTransition {
    /// One body sets to the right as the next rises from the left.
    static var riseAndSet: AnyTransition {
        .asymmetric(insertion: .offset(x: -44, y: 30).combined(with: .scale(scale: 0.6)).combined(with: .opacity),
                    removal: .offset(x: 44, y: 30).combined(with: .scale(scale: 0.6)).combined(with: .opacity))
    }
}

/// Places a ring, the level's body and five planets, in that order, as `DailyOrbit` says.
private struct OrbitLayout: Layout {
    let sun: CGFloat
    let fit: DailyOrbit.Fit
    static let maxWidth: CGFloat = 420

    /// The ring, the body in the middle and the planets.
    private static let pieces = 2 + DailyChallenge.setSize

    private func orbit(_ width: CGFloat, _ subviews: Subviews) -> DailyOrbit {
        let cells = subviews.dropFirst(2).map { Double($0.sizeThatFits(cell(width)).height) }
        return DailyOrbit(width: width, planet: fit.planet, sun: sun, cells: cells, height: fit.height)
    }

    private func cell(_ width: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: DailyOrbit.nameWidth(in: width), height: nil)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // An unspecified or unlimited width gets the widest orbit.
        guard subviews.count == Self.pieces else { return .zero }
        let width = min(max(proposal.width ?? Self.maxWidth, 200), Self.maxWidth)
        return CGSize(width: width, height: orbit(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == Self.pieces else { return }
        let orbit = self.orbit(bounds.width, subviews)
        func at(_ point: DailyOrbit.Point) -> CGPoint { CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y) }
        subviews[0].place(at: at(orbit.center), anchor: .center,
                          proposal: ProposedViewSize(width: orbit.radiusX * 2, height: orbit.radiusY * 2))
        subviews[1].place(at: at(orbit.sun), anchor: .center, proposal: .unspecified)
        for (subview, point) in zip(subviews.dropFirst(2), orbit.planets) {
            let center = at(point)
            subview.place(at: CGPoint(x: center.x, y: center.y - fit.planet / 2), anchor: .top, proposal: cell(bounds.width))
        }
    }
}

/// Small planets in a still honeycomb, as on an Apple Watch: centred lines of five and four, or
/// four and three where names need more room (`Honeycomb`). Every line keeps the same spacing, so
/// each sits in the gaps of the one above.
private struct HoneycombLayout: Layout {
    /// The least width a planet with its name needs.
    let minimum: CGFloat
    private static let gap: CGFloat = 4, lineGap: CGFloat = 8

    private struct Line {
        let items: Range<Int>
        let y: CGFloat, height: CGFloat
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (cell: CGFloat, lines: [Line], height: CGFloat) {
        let most = (width + Self.gap) / 5 - Self.gap >= minimum ? 5 : 4
        let split = Honeycomb.lines(subviews.count, most: most)
        let longest = CGFloat(split.max() ?? 1)
        // Wide pages don't spread them out: they stay close under the ring.
        let cell = min((width + Self.gap) / longest - Self.gap, 84)
        var lines: [Line] = [], first = 0, y: CGFloat = 0
        for count in split {
            let items = first..<(first + count)
            let height = items.map { subviews[$0].sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0
            lines.append(Line(items: items, y: y, height: height))
            first += count
            y += height + Self.lineGap
        }
        return (cell, lines, max(y - Self.lineGap, 0))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(max(proposal.width ?? OrbitLayout.maxWidth, 200), OrbitLayout.maxWidth)
        return CGSize(width: width, height: arrange(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (cell, lines, _) = arrange(bounds.width, subviews)
        for line in lines {
            let count = CGFloat(line.items.count)
            let left = bounds.midX - (count * cell + (count - 1) * Self.gap) / 2
            for (place, index) in line.items.enumerated() {
                let x = left + CGFloat(place) * (cell + Self.gap) + cell / 2
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + line.y), anchor: .top,
                                      proposal: ProposedViewSize(width: cell, height: nil))
            }
        }
    }
}

/// The ring in five parts, one per planet, each lit in its planet's colour once solved.
private struct OrbitRing: View {
    let colors: [Color?]

    var body: some View {
        ZStack {
            ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                RingPart(index: index)
                    .stroke(color ?? .white.opacity(0.22), style: StrokeStyle(lineWidth: color == nil ? 2 : 3.5, lineCap: .round))
                    .shadow(color: color?.opacity(0.8) ?? .clear, radius: 5)
            }
        }
        .allowsHitTesting(false)
    }

    private struct RingPart: Shape {
        let index: Int

        func path(in rect: CGRect) -> Path {
            let middle = DailyOrbit.angle(index)
            // A little short of halfway to the next planet, so the parts read apart.
            let reach = .pi / Double(DailyChallenge.setSize) * 0.93
            var path = Path()
            path.addLines(stride(from: -1.0, through: 1.0, by: 0.05).map { t in
                let angle = middle + reach * t
                return CGPoint(x: rect.midX + rect.width / 2 * cos(angle), y: rect.midY + rect.height / 2 * sin(angle))
            })
            return path
        }
    }
}

/// The middle of the orbit: the level's own body (`LevelBody`), which shines brighter with each
/// puzzle solved, and the count below it.
private struct OrbitMiddle: View {
    let state: LevelState
    let size: CGFloat
    static let lockedOpacity = 0.45

    var body: some View {
        LevelBody(level: state.level, size: size,
                  glow: Double(state.completed.count) / Double(max(state.kinds.count, 1)))
            .opacity(state.looksLocked ? Self.lockedOpacity : 1)
            .overlay(alignment: .bottom) {
                Group {
                    if state.looksLocked {
                        Image(systemName: "lock.fill")
                    } else if state.isCleared {
                        Image(systemName: state.hasUntimed ? "forward.end.fill" : "checkmark").foregroundStyle(state.hasUntimed ? infinityGold : .green)
                    } else {
                        Text("\(state.solved.count)/\(state.kinds.count)").monospacedDigit()
                    }
                }
                .font(.system(size: size * 0.18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, size * 0.1)
                .frame(height: size * 0.29)
                .background(Theme.space.opacity(0.88), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
            }
    }
}

/// One puzzle in the orbit, or among the extras: its planet with its name underneath.
private struct DailyPlanet: View {
    let kind: PuzzleKind
    let level: Difficulty
    let done: Bool
    var precleared = false
    /// A Plus extra beyond the player's five: played for fun, with no reward.
    var isExtra = false
    /// The planet's diameter.
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PlanetCell(kind: kind, done: done, precleared: precleared, isExtra: isExtra, size: size)
                // In the orbit it takes the whole width its name may use. At its own exact width a
                // name could still wrap once drawn, and pull its planet off the ring.
                .frame(maxWidth: isExtra ? nil : .infinity)
        }
        .buttonStyle(PressableStyle())
        .dailyAccessibility(kind, level: level, done: done, precleared: precleared, isExtra: isExtra)
    }
}

private struct PlanetCell: View {
    let kind: PuzzleKind
    let done: Bool
    var precleared = false
    let isExtra: Bool
    let size: CGFloat

    /// Names grow with their planets.
    private var font: Font { size < 60 ? .caption2 : size < 70 ? .caption : .footnote }

    var body: some View {
        VStack(spacing: 4) {
            PlanetDot(kind: kind, size: size)
                // Planets shade off at the rim; the ring must not show through them.
                .background(Circle().fill(Theme.space).padding(1))
                .overlay(alignment: .bottomTrailing) {
                    if done || precleared { SolvedMark(precleared: precleared).font(.system(size: size * 0.34, weight: .bold)).offset(x: 3, y: 2) }
                }
            Text(kind.displayName)
                .font(font.weight(.semibold))
                .multilineTextAlignment(.center)
                // A single word shrinks a little rather than break in two ("Skyscrap-ers").
                .lineLimit(kind.displayName.contains(" ") ? 2 : 1)
                .minimumScaleFactor(kind.displayName.contains(" ") ? 0.8 : 0.7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                // The ring passes behind names; this keeps them readable.
                .background(isExtra ? Color.clear : Theme.space.opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .contentShape(Rectangle())
    }
}

private struct UnlitPlanet: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(Theme.space.opacity(0.6))
            .overlay(Circle().strokeBorder(.white.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
            .frame(width: size, height: size)
            .padding(.bottom, 20)
    }
}

private struct SolvedMark: View {
    var precleared = false
    var body: some View {
        Image(systemName: precleared ? "forward.end.circle.fill" : "checkmark.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, precleared ? infinityGold : .green)
    }
}

/// One puzzle as a full-width row, for accessibility text sizes.
private struct DailyRow: View {
    let kind: PuzzleKind
    let level: Difficulty
    let done: Bool
    var precleared = false
    var isExtra = false
    let action: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var dot: CGFloat = 30

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PlanetDot(kind: kind, size: dot)
                Text(kind.displayName)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if done || precleared { SolvedMark(precleared: precleared).font(.footnote.weight(.bold)) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .cosmicCard(kind.color, radius: 16, emphasis: done ? 0.55 : 1)
        }
        .buttonStyle(PressableStyle())
        .dailyAccessibility(kind, level: level, done: done, precleared: precleared, isExtra: isExtra)
    }
}

private extension View {
    /// How every daily reads aloud, and its id. The first level keeps the plain id; later levels
    /// and extras name theirs, since a type can repeat.
    func dailyAccessibility(_ kind: PuzzleKind, level: Difficulty, done: Bool, precleared: Bool, isExtra: Bool) -> some View {
        accessibilityLabel("Daily \(kind.displayName), \(level.displayName)\(isExtra ? ", extra" : "")\(done ? ", completed" : precleared ? ", pre-cleared, no time record" : "")")
            .accessibilityIdentifier(isExtra ? "daily-extra-\(level.rawValue)-\(kind.rawValue)"
                                     : level == DailyChallenge.tiers[0] ? "daily-\(kind.rawValue)" : "daily-\(level.rawValue)-\(kind.rawValue)")
    }
}

// MARK: Under the orbit

/// What comes next: what clearing the level earns, the way on once it's cleared, or what opens
/// it while it's locked.
private struct LevelFooter: View {
    let day: DayKey
    let state: LevelState
    let open: [Difficulty]
    @Binding var showPlus: Bool
    let pick: (Difficulty) -> Void
    @Environment(ProgressStore.self) private var store

    var body: some View {
        let level = state.level
        let index = DailyChallenge.tiers.firstIndex(of: level) ?? 0
        let next = DailyChallenge.tiers.dropFirst(index + 1).first
        VStack(spacing: 12) {
            if !state.isOpen {
                let previous = DailyChallenge.tiers[max(index - 1, 0)]
                Text("Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles to open \(level.displayName)")
                    .note()
                    .accessibilityLabel("\(level.displayName) locked. Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles to open it.")
                    .accessibilityIdentifier("daily-locked-\(level.rawValue)")
            } else if state.isCleared {
                if state.hasUntimed {
                    Text(state.preclearEarned ? "Pre-cleared · Play for time records" : "Solve one \(level.displayName) or higher Daily for Stardust").note()
                        .accessibilityIdentifier("daily-precleared-\(level.rawValue)")
                }
                if let next {
                    // Moving on to the next level is navigation: no haptic.
                    Button { pick(next) } label: {
                        HStack(spacing: 6) {
                            Text("On to \(next.displayName)")
                            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(Theme.difficultyTint.opacity(0.28), in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.difficultyTint.opacity(0.7)))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("daily-next")
                } else if store.dailyTiersCleared(day) == DailyChallenge.tiers.count {
                    Text("Every level cleared: a \(DailyRewards.fullClearReward) for your sky").note()
                }
                DailyExtras(day: day, level: level, showPlus: $showPlus)
            } else {
                if day == DayKey(date: store.now()), !store.hasDailyStar(day) {
                    NavigationLink {
                        StreakDetailView(today: day)
                    } label: {
                        Label("\(DailyChallenge.setSize) puzzles → Streak star", systemImage: "star.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.yellow)
                            .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Complete \(DailyChallenge.setSize) puzzles for a streak star; open streak")
                    .accessibilityIdentifier("daily-goal-streak")
                } else if let reward = goal(next: next) { Text(reward).note() }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The best thing that clearing this level brings.
    private func goal(next: Difficulty?) -> String? {
        let all = "Clear all \(DailyChallenge.setSize)"
        let cleared = store.dailyTiersCleared(day)
        if day == DayKey(date: store.now()), !store.hasDailyStar(day) { return "\(all) for today's streak star" }
        if cleared + 1 == DailyChallenge.tiers.count { return "\(all) for a \(DailyRewards.fullClearReward)" }
        if cleared + 1 == ProgressStore.tierRewardTiers { return "\(all) for a \(DailyRewards.tierReward)" }
        if let next, !open.contains(next) { return "\(all) to open \(next.displayName)" }
        return nil
    }
}

private extension Text {
    /// A quiet centred line under the orbit.
    func note() -> some View {
        font(.footnote)
            .foregroundStyle(.white.opacity(0.75))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Once a level is cleared, the rest of its puzzle types. With Plus: small planets in a
/// honeycomb, so any number looks right. They earn nothing and don't count toward
/// the ladder or streak. Without it, one line about them.
private struct DailyExtras: View {
    let day: DayKey
    let level: Difficulty
    @Binding var showPlus: Bool
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @Environment(\.playGame) private var play
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The narrowest place that still fits a name: five go on a line where they get this much.
    @ScaledMetric(relativeTo: .caption2) private var cellWidth: CGFloat = 66

    var body: some View {
        let extras = store.dailyExtras(day, tier: level)
        if extras.isEmpty {
            EmptyView()
        } else if purchases.policy(for: store).access(to: .dailyExtras).isPlayable {
            VStack(spacing: 8) {
                Text("\(extras.count) more, just for fun")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .accessibilityLabel("\(extras.count) more \(level.displayName) puzzles, just for fun")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("daily-extras-\(level.rawValue)")
                if typeSize.isAccessibilitySize {
                    ForEach(extras) { kind in
                        DailyRow(kind: kind, level: level, done: isDone(kind), isExtra: true) { start(kind) }
                    }
                } else {
                    HoneycombLayout(minimum: cellWidth) {
                        ForEach(extras) { kind in
                            DailyPlanet(kind: kind, level: level, done: isDone(kind), isExtra: true, size: 42) { start(kind) }
                        }
                    }
                    .frame(maxWidth: OrbitLayout.maxWidth)
                }
            }
        } else {
            // Opening the Plus page is navigation: no haptic.
            Button { showPlus = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(infinityGold)
                    Text("\(extras.count) more \(level.displayName) puzzles with Eternity or Infinity, just for fun")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("daily-extras-plus-\(level.rawValue)")
        }
    }

    private func isDone(_ kind: PuzzleKind) -> Bool { store.dailyCompleted(day, tier: level).contains(kind) }
    private func start(_ kind: PuzzleKind) { play(.daily(kind, day, tier: level)) }
}
