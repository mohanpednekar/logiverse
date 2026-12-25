import PuzzleCore
import SwiftUI

/// Where a player's sky goes so other players can see it. Today nothing is published: there is
/// no shared store yet (CloudKit's public database or Game Center would do). A real publisher
/// takes the `PublicSky` snapshot, which holds only days and rewards, nothing personal.
protocol SkyPublishing {
    func publish(_ sky: PublicSky) async
}

/// Keeps the sky on this device until a shared store exists.
struct LocalOnlySkyPublisher: SkyPublishing {
    func publish(_ sky: PublicSky) async {}
}

/// Everything a sky can hold, for its counters and captions. Names come from `DailyRewards`.
enum SkyReward: CaseIterable, Hashable, Identifiable {
    // The counters and the streak page show these in two rows of three: what a day earns, over
    // what seven in a row form.
    case star, tierReward, fullClear, constellation, galaxy, starburst

    var id: Self { self }

    var name: String {
        switch self {
        case .star: "Star"
        case .constellation: "Constellation"
        case .tierReward: DailyRewards.tierReward
        case .fullClear: DailyRewards.fullClearReward
        case .galaxy: DailyRewards.tierRewardGroup
        case .starburst: DailyRewards.fullClearGroup
        }
    }

    var plural: String {
        switch self {
        case .star: "Stars"
        case .constellation: "Constellations"
        case .tierReward: DailyRewards.tierRewardPlural
        case .fullClear: DailyRewards.fullClearRewardPlural
        case .galaxy: DailyRewards.tierRewardGroupPlural
        case .starburst: DailyRewards.fullClearGroupPlural
        }
    }

    /// Never a star shape: a row of those would read as a rating.
    var symbol: String {
        switch self {
        case .star: "circle.fill"
        case .constellation: "point.3.connected.trianglepath.dotted"
        case .tierReward: "smoke.fill"
        case .fullClear: "rays"
        case .galaxy: "hurricane"
        case .starburst: "burst.fill"
        }
    }

    var howToEarn: String {
        switch self {
        case .star: "Clear five daily challenges to earn the day's star."
        case .constellation: "\(DailyRewards.starsPerConstellation) stars in a row join into a constellation."
        case .tierReward: "Clear 15 daily challenges in one day for a \(name.lowercased())."
        case .fullClear: "Clear all 25 daily challenges in one day for a \(name.lowercased())."
        case .galaxy: "\(DailyRewards.starsPerConstellation) \(Self.tierReward.plural.lowercased()) in a row form a \(name.lowercased())."
        case .starburst: "\(DailyRewards.starsPerConstellation) \(Self.fullClear.plural.lowercased()) in a row form a \(name.lowercased())."
        }
    }

    var tint: Color {
        switch self {
        case .star, .constellation: .yellow
        case .tierReward: .pink
        case .fullClear, .starburst: .orange
        case .galaxy: .purple
        }
    }

    func count(in sky: PublicSky) -> Int {
        switch self {
        case .star: sky.stars.count
        case .constellation: sky.constellations.count
        case .tierReward: sky.nebulae.count
        case .fullClear: sky.supernovae.count
        case .galaxy: sky.galaxies.count
        case .starburst: sky.starbursts.count
        }
    }
}

/// The player's sky, full screen and all around them: drag to look any way at all, straight up
/// and down included, and pinch to travel through it. Every reward has its own place in 3D
/// (`SkyMap`), the same for anyone who views the sky, so this also draws another player's once
/// skies are shared (leave out `today`). Nothing here changes play.
///
/// It draws only while something moves: about twenty seconds after the last touch it rests, and
/// in Low Power Mode or with Reduce Motion it stays still unless the player moves it.
///
/// Haptics: choosing a reward (a tap on it, or a counter that flies to it) is a `select`.
/// Looking around, travelling, opening and closing are navigation and play nothing.
struct SkyView: View {
    private let map: SkyMap
    private let isOwnSky: Bool
    @State private var showHallOfFame = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sky) private var theme
    @State private var motion: SkyMotion
    @State private var size = CGSize(width: 390, height: 844)
    @State private var selection: Selection?
    /// The last counter pressed, and how far back it has stepped.
    @State private var visiting: (reward: SkyReward, index: Int)?
    /// A counter with nothing to visit says how to earn its reward.
    @State private var explaining: SkyReward?
    @State private var lastDrag: CGSize?
    @State private var lastPinch: CGFloat?
    @GestureState private var isDragging = false
    @GestureState private var isPinching = false
    @State private var awakeUntil = Date.now
    @State private var isAwake = true

    enum Selection: Hashable {
        case day(DayKey)
        case constellation(Int)
        case galaxy(Int)
        case starburst(Int)
    }

    /// - Parameters:
    ///   - today: the viewer's day on their own sky, which marks where the next stars go and
    ///     shows the week's meteor shower.
    ///   - opening: a reward to open on, with the newest one chosen (or how to earn the first).
    init(sky: PublicSky, today: DayKey? = nil, opening: SkyReward? = nil) {
        let map = SkyMap(sky, today: today)
        self.map = map
        self.isOwnSky = today != nil
        guard let opening else {
            _motion = State(initialValue: .rest(SkyCamera(lookingAt: map.home)))
            return
        }
        guard let newest = Self.selection(opening, back: 0, in: map), let view = Self.view(of: newest, in: map) else {
            // An empty sky already says where the first star goes and how to earn it.
            _explaining = State(initialValue: map.days.isEmpty && opening == .star ? nil : opening)
            _motion = State(initialValue: .rest(SkyCamera(lookingAt: map.home)))
            return
        }
        _selection = State(initialValue: newest)
        _visiting = State(initialValue: (reward: opening, index: 0))
        _motion = State(initialValue: .rest(SkyCamera(lookingAt: view.point, travel: view.travel)))
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !isAwake || reduceMotion)) { context in
                let now = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    let lens = motion.camera(at: now).lens(width: size.width, height: size.height)
                    SkyPainter(map: map, theme: theme, lens: lens, time: calm ? nil : now, selection: selection)
                        .paint(in: ctx, size: size)
                }
            }
            // Touches are read in the full-screen space the sky is drawn in, so these come before
            // `ignoresSafeArea`.
            .contentShape(Rectangle())
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onTapGesture { choose(at: $0) }
            .simultaneousGesture(drag)
            .simultaneousGesture(pinch)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sky")
            .accessibilityValue(spokenValue)
            .accessibilityHint("Swipe up or down to visit each day's rewards.")
            .accessibilityAdjustableAction { step($0) }
            .accessibilityIdentifier("sky-canvas")
            .ignoresSafeArea()

            VStack(spacing: 12) {
                header
                Spacer(minLength: 0)
                caption
                counters
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            // The sky is the page, so its controls stop growing before they cover it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .background(theme.bottom.ignoresSafeArea())
        .sheet(isPresented: $showHallOfFame) {
            NavigationStack {
                HallOfFameView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showHallOfFame = false } } }
            }
        }
        .onChange(of: showHallOfFame) { _, showing in
            if showing { motion = .rest(motion.camera(at: now)); isAwake = false }
            else { stayAwake() }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear(perform: arrive)
        .task(id: awakeUntil) {
            isAwake = true
            try? await Task.sleep(for: .seconds(max(awakeUntil.timeIntervalSinceNow, 0)))
            guard !Task.isCancelled else { return }
            // Park the camera, so a resting sky never depends on the paused clock.
            motion = .rest(motion.camera(at: now))
            isAwake = false
        }
        // A gesture the system cancels never ends, so forget where it was.
        .onChange(of: isDragging) { _, active in if !active { lastDrag = nil } }
        .onChange(of: isPinching) { _, active in if !active { lastPinch = nil } }
    }

    // MARK: Looking around

    /// Still unless the player moves it.
    private var calm: Bool { reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled }
    private var now: Double { Date.now.timeIntervalSinceReferenceDate }
    private var focal: Double { SkyCamera.focal(width: size.width, height: size.height) }

    /// Keeps the sky moving for a while. Extends in steps, so a long drag doesn't restart the
    /// countdown on every touch event.
    private func stayAwake() {
        let span: Double = calm ? 3 : 20
        if !isAwake || awakeUntil.timeIntervalSinceNow < span * 0.8 { awakeUntil = Date.now.addingTimeInterval(span) }
    }

    /// Opens on a wide view and glides in to where the sky starts: the reward the player came
    /// from, or else the newest ones.
    private func arrive() {
        stayAwake()
        guard !reduceMotion else { return }
        let target = motion.camera(at: now)
        var far = target.turned(right: -0.5, up: 0)
        far.travel = SkyCamera.travels.lowerBound
        motion = .fly(from: far, to: target, at: now, seconds: 1.8)
    }

    private func fly(to point: SkyPoint, travel: Double) {
        let current = motion.camera(at: now)
        let target = current.facing(point, travel: travel)
        motion = reduceMotion ? .rest(target) : .fly(from: current, to: target, at: now)
        stayAwake()
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                let last = lastDrag ?? value.translation
                lastDrag = value.translation
                // Fingers spreading to travel shouldn't turn the view as well.
                guard !isPinching else { return }
                motion = .rest(motion.camera(at: now).dragged(dx: value.translation.width - last.width,
                                                              dy: value.translation.height - last.height, focal: focal))
                stayAwake()
            }
            .onEnded { value in
                lastDrag = nil
                if !reduceMotion, !isPinching {
                    motion = .coast(motion.camera(at: now), dx: value.velocity.width, dy: value.velocity.height,
                                    focal: focal, at: now)
                    stayAwake()
                }
                forgetIfOutOfView()
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, state, _ in state = true }
            .onChanged { value in
                let last = lastPinch ?? 1
                lastPinch = value.magnification
                motion = .rest(motion.camera(at: now).pinched(by: value.magnification / max(last, 0.01)))
                stayAwake()
            }
            .onEnded { _ in lastPinch = nil }
    }

    /// Looking away from the chosen reward lets go of it, so the caption never names something
    /// that's no longer on screen.
    private func forgetIfOutOfView() {
        guard let selection else { return }
        let chosen = Self.view(of: selection, in: map)?.point
        // Where the view will be once a flick has died away.
        let lens = motion.camera(at: now + 2).lens(width: size.width, height: size.height)
        if let chosen, let spot = lens.spot(chosen), lens.shows(spot, radius: 0.5) { return }
        self.selection = nil
        visiting = nil
    }

    // MARK: Choosing rewards

    private func choose(at point: CGPoint) {
        stayAwake()
        let lens = motion.camera(at: now).lens(width: size.width, height: size.height)
        visiting = nil
        explaining = nil
        switch map.target(atX: point.x, y: point.y, through: lens) {
        case .day(let day): selection = .day(day)
        case .galaxy(let index): selection = .galaxy(index)
        case .starburst(let index): selection = .starburst(index)
        case nil:
            selection = nil
            return
        }
        Haptics.shared.play(.select)
    }

    /// Flies to the newest reward of a type, then one further back on each press.
    private func visit(_ reward: SkyReward) {
        let count = reward.count(in: map.sky)
        guard count > 0 else {
            visiting = nil
            selection = nil
            explaining = reward
            AccessibilityNotification.Announcement(reward.howToEarn).post()
            return
        }
        explaining = nil
        let back = visiting.map { $0.reward == reward ? ($0.index + 1) % count : 0 } ?? 0
        visiting = (reward, back)
        if let next = Self.selection(reward, back: back, in: map) { show(next) }
        AccessibilityNotification.Announcement(spokenValue).post()
    }

    /// The reward of a type that is `back` steps older than the newest, if there is one.
    private static func selection(_ reward: SkyReward, back: Int, in map: SkyMap) -> Selection? {
        let index = reward.count(in: map.sky) - 1 - back
        guard index >= 0 else { return nil }
        switch reward {
        case .star: return .day(map.sky.stars[index])
        case .constellation: return .constellation(index)
        case .tierReward: return .day(map.sky.nebulae[index])
        case .fullClear: return .day(map.sky.supernovae[index])
        case .galaxy: return .galaxy(index)
        case .starburst: return .starburst(index)
        }
    }

    /// Where a reward is, and how far to travel towards it for a good look.
    private static func view(of selection: Selection, in map: SkyMap) -> (point: SkyPoint, travel: Double)? {
        switch selection {
        case .day(let day): return map.position(of: day).map { (point: $0, travel: 1.6) }
        case .constellation(let index): return (point: map.constellations[index].center, travel: 0.8)
        case .galaxy(let index): return (point: map.galaxies[index].center, travel: 2.6)
        case .starburst(let index): return (point: map.starbursts[index].center, travel: 2.6)
        }
    }

    private func show(_ next: Selection) {
        selection = next
        guard let view = Self.view(of: next, in: map) else { return }
        fly(to: view.point, travel: view.travel)
        Haptics.shared.play(.select)
    }

    /// VoiceOver's swipe up and down: the next or previous day that earned something.
    private func step(_ direction: AccessibilityAdjustmentDirection) {
        let days = map.days
        guard !days.isEmpty else { return }
        visiting = nil
        explaining = nil
        guard case .day(let current)? = selection, let index = days.firstIndex(of: current) else {
            show(.day(days[days.count - 1]))
            return
        }
        let next = direction == .increment ? index + 1 : index - 1
        if days.indices.contains(next) { show(.day(days[next])) }
    }

    // MARK: Controls

    private var header: some View {
        HStack {
            // Leaving the sky is navigation: no haptic.
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("sky-close")
            Spacer()
            if isOwnSky {
                Button { showHallOfFame = true } label: {
                    Image(systemName: "trophy.fill")
                        .font(.headline).foregroundStyle(.yellow)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Hall of Fame")
                .accessibilityIdentifier("sky-hall-of-fame")
            }
        }
    }

    private var caption: some View {
        VStack(spacing: 2) {
            Text(captionTitle).font(.subheadline.weight(.semibold))
            if let detail = captionDetail {
                Text(detail).font(.caption).foregroundStyle(.white.opacity(0.75))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: .black.opacity(0.7), radius: 4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sky-caption")
    }

    private var counters: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
            ForEach(SkyReward.allCases, id: \.self) { reward in
                let count = reward.count(in: map.sky)
                Button { visit(reward) } label: {
                    VStack(spacing: 3) {
                        Label("\(count)", systemImage: reward.symbol)
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .labelStyle(CounterLabelStyle())
                        Text(count == 1 ? reward.name : reward.plural)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .opacity(count == 0 ? 0.55 : 1)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(visiting?.reward == reward ? Color.white.opacity(0.14) : .clear,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(count) \(count == 1 ? reward.name : reward.plural)")
                .accessibilityHint(count == 0 ? "Says how to earn one." : "Shows the newest, then older ones.")
                .accessibilityIdentifier("sky-visit-\(String(describing: reward))")
            }
        }
        .padding(4)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
    }

    private struct CounterLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon.imageScale(.small)
                configuration.title
            }
        }
    }

    // MARK: Words

    private var captionTitle: String {
        if let explaining { return explaining.howToEarn }
        switch selection {
        case .day(let day):
            // Come for a Nebula and it's called one, whatever else that day earned.
            if let visiting { return visiting.reward.name }
            if map.sky.supernovae.contains(day) { return SkyReward.fullClear.name }
            let earned = [map.sky.stars.contains(day) ? SkyReward.star.name : nil,
                          map.sky.nebulae.contains(day) ? SkyReward.tierReward.name : nil].compactMap { $0 }
            return earned.joined(separator: " and ")
        case .constellation:
            return SkyReward.constellation.name
        case .galaxy:
            return SkyReward.galaxy.name
        case .starburst:
            return SkyReward.starburst.name
        case nil:
            if map.days.isEmpty {
                return map.upcoming.isEmpty ? "No stars here yet" : "The bright ring is where your first star goes"
            }
            return "Drag to look around, pinch to travel"
        }
    }

    private var captionDetail: String? {
        guard explaining == nil else { return nil }
        switch selection {
        case .day(let day):
            let date = day.date().formatted(date: .abbreviated, time: .omitted)
            guard let group = map.constellation(containing: day) else { return date }
            return "\(date), in the constellation of \(Self.span(group.days))"
        case .constellation(let index):
            return Self.span(map.constellations[index].days)
        case .galaxy(let index):
            return "\(SkyReward.tierReward.plural) from \(Self.span(map.galaxies[index].days))"
        case .starburst(let index):
            return "\(SkyReward.fullClear.plural) from \(Self.span(map.starbursts[index].days))"
        case nil:
            if map.days.isEmpty { return map.upcoming.isEmpty ? nil : SkyReward.star.howToEarn }
            return map.upcoming.isEmpty ? nil : "The bright ring is where your next star goes."
        }
    }

    private static func span(_ days: [DayKey]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return "\(first.date().formatted(style)) to \(last.date().formatted(style.year()))"
    }

    private var spokenValue: String {
        if selection == nil, !map.days.isEmpty {
            return SkyReward.allCases.map { reward in
                let count = reward.count(in: map.sky)
                return "\(count) \((count == 1 ? reward.name : reward.plural).lowercased())"
            }.formatted(.list(type: .and))
        }
        return [captionTitle, captionDetail].compactMap { $0 }.joined(separator: ". ")
    }
}
