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
enum SkyReward: CaseIterable, Hashable {
    // The counters show these in two rows: what a day earns, over what seven in a row form.
    case star, tierReward, fullClear, constellation, galaxy, starburst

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

    func count(in map: SkyMap) -> Int {
        switch self {
        case .star: map.sky.stars.count
        case .constellation: map.constellations.count
        case .tierReward: map.sky.nebulae.count
        case .fullClear: map.sky.supernovae.count
        case .galaxy: map.galaxies.count
        case .starburst: map.starbursts.count
        }
    }
}

/// The player's sky, full screen and all around them: drag to look around, pinch to travel
/// through it. Every reward has its own place in 3D (`SkyMap`), the same for anyone who views
/// the sky, so this also draws another player's once skies are shared (leave out `today`).
/// Nothing here changes play.
///
/// It draws only while something moves: about twenty seconds after the last touch it rests, and
/// in Low Power Mode or with Reduce Motion it stays still unless the player moves it.
///
/// Haptics: choosing a reward (a tap on it, or a counter that flies to it) is a `select`.
/// Looking around, travelling, opening and closing are navigation and play nothing.
struct SkyView: View {
    private let map: SkyMap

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

    /// - Parameter today: the viewer's day on their own sky, which marks where the next stars go
    ///   and shows the week's meteor shower.
    init(sky: PublicSky, today: DayKey? = nil) {
        let map = SkyMap(sky, today: today)
        self.map = map
        _motion = State(initialValue: .rest(SkyCamera(lookingAt: map.home)))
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
            .accessibilityLabel("Your sky")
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

    /// Opens on a wide view and glides in to the newest rewards.
    private func arrive() {
        stayAwake()
        guard !reduceMotion else { return }
        var far = SkyCamera(lookingAt: map.home, travel: SkyCamera.travels.lowerBound)
        far.yaw -= 0.5
        motion = .fly(from: far, to: SkyCamera(lookingAt: map.home), at: now, seconds: 1.8)
    }

    private func fly(to point: SkyPoint, travel: Double) {
        let target = SkyCamera(lookingAt: point, travel: travel)
        motion = reduceMotion ? .rest(target) : .fly(from: motion.camera(at: now), to: target, at: now)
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
        let chosen: SkyPoint?
        switch selection {
        case .day(let day): chosen = map.position(of: day)
        case .constellation(let index): chosen = map.constellations[index].center
        case .galaxy(let index): chosen = map.galaxies[index].center
        case .starburst(let index): chosen = map.starbursts[index].center
        case nil: return
        }
        // Where the view will be once a flick has died away.
        let lens = motion.camera(at: now + 2).lens(width: size.width, height: size.height)
        if let chosen, let spot = lens.spot(chosen), lens.shows(spot, radius: 0.5) { return }
        selection = nil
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
        let count = reward.count(in: map)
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
        let index = count - 1 - back
        switch reward {
        case .star: show(.day(map.sky.stars[index]))
        case .constellation: show(.constellation(index))
        case .tierReward: show(.day(map.sky.nebulae[index]))
        case .fullClear: show(.day(map.sky.supernovae[index]))
        case .galaxy: show(.galaxy(index))
        case .starburst: show(.starburst(index))
        }
        AccessibilityNotification.Announcement(spokenValue).post()
    }

    private func show(_ next: Selection) {
        selection = next
        switch next {
        case .day(let day):
            guard let point = map.position(of: day) else { return }
            fly(to: point, travel: 1.6)
        case .constellation(let index):
            fly(to: map.constellations[index].center, travel: 0.8)
        case .galaxy(let index):
            fly(to: map.galaxies[index].center, travel: 2.6)
        case .starburst(let index):
            fly(to: map.starbursts[index].center, travel: 2.6)
        }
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
        ZStack {
            Text("Your sky")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .shadow(color: .black.opacity(0.6), radius: 4)
                .accessibilityAddTraits(.isHeader)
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
                let count = reward.count(in: map)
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
                let count = reward.count(in: map)
                return "\(count) \((count == 1 ? reward.name : reward.plural).lowercased())"
            }.formatted(.list(type: .and))
        }
        return [captionTitle, captionDetail].compactMap { $0 }.joined(separator: ". ")
    }
}
