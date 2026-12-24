import Accessibility
import PuzzleCore
import SwiftUI

/// A body to fly from or to, drawn at any size: `FlightBody { LevelBody(level: .easy, size: $0) }`.
@MainActor
struct FlightBody {
    /// Bodies are drawn once at this size and scaled, so a flight never redraws them.
    static let drawnSize: CGFloat = 180
    let view: AnyView

    init<Content: View>(@ViewBuilder _ content: (CGFloat) -> Content) {
        view = AnyView(content(Self.drawnSize).frame(width: Self.drawnSize, height: Self.drawnSize))
    }
}

/// One flight through space, over the whole screen: see `FlightPath` for how it moves. With
/// Reduce Motion it is a plain cross-fade.
///
/// A flight either lands by itself (a tap skips it) or `waitsForTap`: it stops on arrival, with
/// the new body and the words on show, until the player taps (a tap before then skips to the
/// arrival). A `journey` carries the whole screen into space and back (`FlightPath.screen`); it is
/// kept for the first flight to each level or league.
@MainActor
struct SpaceFlight: Identifiable {
    enum Route {
        /// Past one body and on to the next.
        case travel(from: FlightBody, to: FlightBody)
        /// Nowhere left to go: the others come and circle this one.
        case gather(FlightBody, with: [FlightBody])
    }

    let id = UUID()
    let route: Route
    /// Shown, and read aloud, on arrival.
    let title: String
    var subtitle: String?
    /// Higher up a ladder, a grander flight.
    var grandeur: FlightGrandeur = .quiet
    /// The whole screen flies away into space and the next one flies back in.
    var journey = false
    /// Stops on arrival until the player taps.
    var waitsForTap = false
    /// Played at take-off and on arrival, or nothing (see HAPTICS.md). `launch`, `voyage` and
    /// `gather` last as long as the flight and end if it's skipped.
    var departure: HapticEvent?
    var arrival: HapticEvent?
    /// Called once while the screen behind is hidden, to change it unseen.
    var onHidden: () -> Void = {}
    /// Called once when the flight lands or is skipped, after `onHidden`.
    var onFinish: () -> Void = {}

    /// Seconds from take-off to landing, when nothing waits.
    func duration(reduceMotion: Bool) -> Double {
        grandeur.duration(journey: journey, reduceMotion: reduceMotion)
    }
}

/// Where a flight is at one moment.
struct FlightMoment {
    /// Progress along `FlightPath`.
    var p: Double
    /// Seconds since it arrived and began to wait (0 before), frozen once it lands.
    var waited: Double = 0
    /// How far it has landed after the tap, 0 to 1.
    var landed: Double = 0
}

/// Holds the flight on screen. `RootView` draws it over everything, tabs included; any screen
/// starts one with `@Environment(FlightDeck.self) var deck; deck.fly(...)`.
@MainActor
@Observable
final class FlightDeck {
    private(set) var flight: SpaceFlight?
    private(set) var isActive = true
    @ObservationIgnored private var lastArrival: HapticEvent?

    func setActive(_ active: Bool) {
        isActive = active
        if !active { cancel() }
    }

    private func stopLastArrival() {
        if let lastArrival { haptics.stop(lastArrival) }
        lastArrival = nil
    }
    /// Where the bodies belong on the screen behind, in global coordinates: a flight lifts off
    /// from there and lands there. Keep it up to date if that screen changes. Without one, the
    /// flight happens in the middle of the screen.
    var place: CGRect?
    /// When the flight took off, arrived and began to wait, and was tapped to land.
    private(set) var startedAt = Date.now
    private(set) var arrivedAt: Date?
    private(set) var landingAt: Date?
    @ObservationIgnored private var wasHidden = false
    @ObservationIgnored private let haptics: Haptics
    @ObservationIgnored private let music: GameMusic

    init(haptics: Haptics? = nil, music: GameMusic? = nil) {
        self.haptics = haptics ?? .shared
        self.music = music ?? .shared
    }

    func fly(_ flight: SpaceFlight, from place: CGRect? = nil) {
        // One at a time: whatever was in the air lands first.
        guard isActive else { return }
        finish(playArrival: false)
        stopLastArrival()
        self.place = place
        wasHidden = false
        startedAt = .now
        arrivedAt = nil
        landingAt = nil
        self.flight = flight
        music.beginAnticipation(flight.id, grandeur: flight.grandeur)
        if let event = flight.departure {
            let base = event == .voyage ? FlightPath.journeyDuration : FlightPath.duration
            haptics.play(event, grandeur: flight.grandeur, timeScale: flight.duration(reduceMotion: false) / base)
        }
        AccessibilityNotification.Announcement([flight.title, flight.subtitle].compactMap { $0 }.joined(separator: ". ")).post()
    }

    /// Where the flight is at `date`.
    func moment(at date: Date, reduceMotion: Bool) -> FlightMoment {
        guard let flight else { return FlightMoment(p: 1) }
        if let frozen = SpaceFlightView.frozenAt {
            let after = max(0, (frozen - FlightPath.held) / (1 - FlightPath.held))
            return FlightMoment(p: frozen, waited: flight.waitsForTap && frozen >= FlightPath.held ? 1.5 : 0,
                                landed: flight.waitsForTap ? after : 0)
        }
        let duration = flight.duration(reduceMotion: reduceMotion)
        guard flight.waitsForTap else {
            return FlightMoment(p: min(max(date.timeIntervalSince(startedAt) / duration, 0), 1))
        }
        guard let arrivedAt else {
            return FlightMoment(p: min(max(date.timeIntervalSince(startedAt) / duration, 0), FlightPath.held))
        }
        guard let landingAt else {
            return FlightMoment(p: FlightPath.held, waited: date.timeIntervalSince(arrivedAt))
        }
        let landed = min(max(date.timeIntervalSince(landingAt) / (duration * (1 - FlightPath.held)), 0), 1)
        return FlightMoment(p: FlightPath.held + (1 - FlightPath.held) * landed,
                            waited: landingAt.timeIntervalSince(arrivedAt), landed: landed)
    }

    /// The screen behind is hidden now.
    func hide(_ id: UUID) {
        guard let flight, flight.id == id, !wasHidden else { return }
        wasHidden = true
        music.approach(id)
        flight.onHidden()
    }

    /// A flight that waits for a tap has arrived: its departure gives way to its arrival, and it
    /// waits. Does nothing for one already arrived.
    func arrive(_ id: UUID) {
        guard let flight, flight.id == id, flight.waitsForTap, arrivedAt == nil else { return }
        hide(id)
        guard self.flight?.id == id else { return }
        arrivedAt = .now
        if let event = flight.departure { haptics.stop(event) }
        if let event = flight.arrival {
            lastArrival = event
            haptics.play(event, grandeur: flight.grandeur)
        }
    }

    /// The player tapped: a flight that waits skips to its arrival, then lands; any other lands now.
    func advance(_ id: UUID) {
        guard let flight, flight.id == id else { return }
        if !flight.waitsForTap { finish() } else if arrivedAt == nil { arrive(id) } else if landingAt == nil {
            stopLastArrival()
            landingAt = .now
        }
    }

    /// Lands the flight, now if it's still in the air.
    func finish(playArrival: Bool = true) {
        guard let flight else { return }
        hide(flight.id)
        guard self.flight?.id == flight.id else { return }
        let arrived = arrivedAt != nil
        self.flight = nil
        music.endAnticipation(flight.id)
        if !arrived {
            if let event = flight.departure { haptics.stop(event) }
            if playArrival, let event = flight.arrival {
                lastArrival = event
                haptics.play(event, grandeur: flight.grandeur)
            }
        } else {
            stopLastArrival()
        }
        flight.onFinish()
    }

    /// An obsolete flight must not switch the screen or play its arrival.
    func cancel() {
        stopLastArrival()
        guard let flight else { return }
        self.flight = nil
        music.endAnticipation(flight.id)
        if arrivedAt == nil, let event = flight.departure { haptics.stop(event) }
        flight.onFinish()
    }

    func finish(_ id: UUID) {
        if flight?.id == id { finish() }
    }

    /// Whether the whole screen flies now (a journey, unless Reduce Motion is on).
    func carriesScreen(reduceMotion: Bool) -> Bool { flight?.journey == true && !reduceMotion }
}

/// On a journey, the screen behind lifts into space and flies away, then the next one flies in
/// (`FlightPath.screen`); space shows around it. Nothing moves with Reduce Motion.
struct FlightScreen: ViewModifier {
    let deck: FlightDeck
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Always the same views, still when nothing flies, so the screens keep their state.
    func body(content: Content) -> some View {
        let carrying = deck.carriesScreen(reduceMotion: reduceMotion)
        TimelineView(.animation(paused: !carrying || SpaceFlightView.frozenAt != nil)) { context in
            let moment = deck.moment(at: context.date, reduceMotion: false)
            let pose = carrying ? FlightPath.screen(at: moment.p) : FlightPath.ScreenPose()
            GeometryReader { geo in
                content
                    // Clipped to a card only in flight: at rest nothing is cut, safe areas included.
                    .clipShape(RoundedRectangle(cornerRadius: pose.corner, style: .continuous).inset(by: carrying ? 0 : -10_000))
                    .compositingGroup()
                    .shadow(color: .white.opacity(carrying ? 0.25 * (1 - pose.scale) : 0), radius: carrying ? 30 : 0)
                    .rotation3DEffect(.degrees(pose.tilt), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.6)
                    .scaleEffect(pose.scale)
                    .offset(y: -pose.lift * geo.size.height)
                    .opacity(pose.opacity)
            }
            .background {
                if carrying, let flight = deck.flight {
                    SpaceBackdrop(flight: flight, moment: moment).ignoresSafeArea()
                }
            }
        }
    }
}

/// Space and its rushing stars, behind everything else in a flight.
private struct SpaceBackdrop: View {
    let flight: SpaceFlight
    let moment: FlightMoment
    @Environment(\.sky) private var sky
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let g = flight.grandeur
        let calm = SpaceFlightView.settling(moment, flight: flight)
        GeometryReader { geo in
            ZStack {
                Theme.space
                RadialGradient(colors: [sky.glow.opacity(g.glow * (1 + (reduceMotion ? 0 : 0.2) * calm * sin(min(moment.waited, 1.5) * 2))), .clear],
                               center: UnitPoint(x: 0.5, y: SpaceFlightView.eyeLine), startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height) * (0.5 + 0.2 * g.level))
                if !reduceMotion {
                    StarStreaks(progress: moment.p, drift: 0.015 * min(moment.waited, 1.5), share: g.stars, stretch: g.streaks)
                }
            }
        }
    }
}

struct SpaceFlightView: View {
    let flight: SpaceFlight
    @Environment(FlightDeck.self) private var deck
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sky) private var sky

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: Self.frozenAt != nil)) { context in
                scene(deck.moment(at: context.date, reduceMotion: reduceMotion), size: geo.size, origin: geo.frame(in: .global).origin)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { deck.advance(flight.id) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([flight.title, flight.subtitle].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint(!flight.waitsForTap ? "Skips the flight" : deck.arrivedAt == nil ? "Skips to the arrival" : "Continues")
        .accessibilityAddTraits([.isButton, .isModal])
        .accessibilityAction { deck.advance(flight.id) }
        .accessibilityIdentifier("space-flight")
        .onChange(of: reduceMotion) { _, _ in deck.finish(flight.id) }
        .task {
            if let frozen = Self.frozenAt {
                // A still picture: the screen behind is as it would be at that moment.
                if frozen >= FlightPath.hidden { deck.hide(flight.id) }
                return
            }
            let duration = flight.duration(reduceMotion: reduceMotion)
            try? await Task.sleep(for: .seconds(duration * FlightPath.hidden))
            guard !Task.isCancelled else { return }
            deck.hide(flight.id)
            if flight.waitsForTap {
                try? await Task.sleep(for: .seconds(duration * (FlightPath.held - FlightPath.hidden)))
                guard !Task.isCancelled else { return }
                // Here it waits for the player.
                deck.arrive(flight.id)
            } else {
                try? await Task.sleep(for: .seconds(duration * (1 - FlightPath.hidden)))
                guard !Task.isCancelled else { return }
                deck.finish(flight.id)
            }
        }
        .task(id: deck.landingAt) {
            guard deck.landingAt != nil else { return }
            // A still picture has no landing to watch: the tap lands it at once.
            if Self.frozenAt == nil {
                try? await Task.sleep(for: .seconds(flight.duration(reduceMotion: reduceMotion) * (1 - FlightPath.held)))
                guard !Task.isCancelled else { return }
            }
            deck.finish(flight.id)
        }
    }

    /// How much the arrival's extras show (rings, rays, the tap prompt): they fade in as the new
    /// body arrives and out as it lands.
    static func settling(_ m: FlightMoment, flight: SpaceFlight) -> Double {
        if flight.waitsForTap { return min(m.waited / 0.6, 1) * (1 - m.landed) }
        return FlightPath.ease(m.p, 0.68, 0.74) * (1 - FlightPath.ease(m.p, 0.80, 0.88))
    }

    /// Seconds the arrival's extras have been turning.
    private func idle(_ m: FlightMoment) -> Double {
        flight.waitsForTap ? min(m.waited, 1.5) : max(0, m.p - 0.68) * flight.duration(reduceMotion: reduceMotion)
    }

    @ViewBuilder
    private func scene(_ m: FlightMoment, size: CGSize, origin: CGPoint) -> some View {
        let p = m.p
        let g = flight.grandeur
        // On a journey space is drawn behind the flying screen, not over it.
        let carries = deck.carriesScreen(reduceMotion: reduceMotion)
        let cover = FlightPath.cover(at: p)
        let calm = Self.settling(m, flight: flight)
        ZStack {
            if !carries {
                SpaceBackdrop(flight: flight, moment: m).opacity(cover)
            }
            if reduceMotion {
                fade(p, size: size, cover: cover)
            } else {
                let middle = CGPoint(x: size.width / 2, y: size.height * Self.eyeLine)
                let across = Self.rest(size) * 1.9
                if g.rays > 0 {
                    Rays(turn: idle(m) * 0.12)
                        .frame(width: across * 4, height: across * 4)
                        .opacity(g.rays * 0.55 * calm)
                        .position(middle)
                }
                ForEach(0..<g.rings, id: \.self) { ring in
                    let phase = (idle(m) * 0.45 + Double(ring) / Double(max(g.rings, 1))).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .strokeBorder(sky.glow.opacity(0.9), lineWidth: 2 + 2 * g.level)
                        .frame(width: across * (0.95 + 1.6 * phase), height: across * (0.95 + 1.6 * phase))
                        .opacity((1 - phase) * 0.6 * calm)
                        .position(middle)
                }
                bodies(m, size: size, origin: origin, cover: cover, journey: carries)
                // A gentle local halo settles around the arrival, without a white-screen flash.
                RadialGradient(colors: [sky.glow.opacity(g.arrivalHalo * calm), .clear],
                               center: .center, startRadius: across * 0.35, endRadius: across * 1.2)
                    .frame(width: across * 2.4, height: across * 2.4)
                    .position(middle)
                    .allowsHitTesting(false)
            }
            VStack(spacing: 6) {
                Text(flight.title)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let subtitle = flight.subtitle {
                    Text(subtitle)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.75))
                }
                if flight.waitsForTap {
                    Text("Tap to continue")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 14)
                        .opacity(calm)
                }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .opacity(reduceMotion ? cover : FlightPath.words(at: p))
            .position(x: size.width / 2, y: size.height * 0.76)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Bodies

    @ViewBuilder
    private func bodies(_ m: FlightMoment, size: CGSize, origin: CGPoint, cover: Double, journey: Bool) -> some View {
        let p = m.p
        // The new body breathes while the flight waits.
        let breathe = 1 + 0.03 * min(m.waited / 0.6, 1) * (1 - m.landed) * sin(min(m.waited, 1.5) * 2.2)
        switch flight.route {
        case .travel(let from, let to):
            show(to, FlightPath.arriving(at: p), size: size, origin: origin, cover: cover, breathe: breathe)
            // On a journey the old body leaves inside the screen.
            if !journey {
                show(from, FlightPath.departing(at: p), size: size, origin: origin, cover: cover)
            }
        case .gather(let middle, let others):
            // On a journey the middle body leaves inside the screen too, and shows here once the
            // screen has gone.
            let inside = journey && p < FlightPath.hidden ? 1 - FlightPath.screen(at: p).opacity : 1
            show(middle, FlightPath.gathering(at: p), size: size, origin: origin, cover: cover, breathe: breathe)
                .opacity(inside)
            // While it waits, the others keep circling slowly.
            let drift = 0.25 * min(m.waited, 1.5)
            ForEach(others.indices, id: \.self) { index in
                let pose = FlightPath.companion(index, of: others.count, at: p)
                let rest = Self.rest(size) * pose.scale
                let x = pose.x * cos(drift) - pose.y * sin(drift), y = pose.x * sin(drift) + pose.y * cos(drift)
                others[index].view
                    .scaleEffect(rest / FlightBody.drawnSize)
                    .opacity(pose.opacity * cover)
                    .position(x: size.width * (0.5 + x), y: size.height * Self.eyeLine + size.width * y)
            }
        }
    }

    /// The middle of the action, a little above the middle of the screen, leaving room for words.
    static let eyeLine = 0.42

    /// A body's size mid-flight, where a pose's scale is 1.
    private static func rest(_ size: CGSize) -> Double { min(size.width, size.height) * 0.24 }

    private func show(_ body: FlightBody, _ pose: FlightPath.Pose, size: CGSize, origin: CGPoint, cover: Double,
                      breathe: Double = 1) -> some View {
        let place = deck.place
        let home = place == nil ? 0 : pose.home
        let flying = CGPoint(x: size.width * (0.5 + pose.x), y: size.height * (Self.eyeLine + pose.y))
        let resting = place.map { CGPoint(x: $0.midX - origin.x, y: $0.midY - origin.y) } ?? flying
        let across = Self.rest(size) * pose.scale * breathe * (1 - home) + (place?.width ?? 0) * home
        return body.view
            .scaleEffect(max(across, 1) / FlightBody.drawnSize)
            // With no place to go back to, it fades with the space around it.
            .opacity(place == nil ? pose.opacity * cover : pose.opacity)
            .position(x: flying.x + (resting.x - flying.x) * home, y: flying.y + (resting.y - flying.y) * home)
    }

    /// Reduce Motion: nothing moves, one body fades into the next.
    @ViewBuilder
    private func fade(_ p: Double, size: CGSize, cover: Double) -> some View {
        let scale = Self.rest(size) * 1.6 / FlightBody.drawnSize
        ZStack {
            switch flight.route {
            case .travel(let from, let to):
                from.view.opacity(p < 0.5 ? 1 - p * 2 : 0)
                to.view.opacity(p < 0.5 ? p * 2 : 1)
            case .gather(let middle, _):
                middle.view
            }
        }
        .scaleEffect(scale)
        .opacity(cover)
        .position(x: size.width / 2, y: size.height * Self.eyeLine)
    }

    /// Debug builds launched with `-flight-at 0.45` hold a flight at that moment, for pictures.
    static let frozenAt: Double? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-flight-at"), i + 1 < arguments.count { return Double(arguments[i + 1]) }
        #endif
        return nil
    }()
}

/// Rays turning slowly behind a body that has arrived, fading toward their ends.
private struct Rays: View {
    let turn: Double

    var body: some View {
        Canvas { ctx, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let reach = min(size.width, size.height) / 2
            var path = Path()
            let count = 14
            for k in 0..<count {
                let angle = turn + Double(k) / Double(count) * 2 * Double.pi
                let spread = k.isMultiple(of: 2) ? 0.07 : 0.035
                path.move(to: middle)
                path.addLine(to: CGPoint(x: middle.x + cos(angle - spread) * reach, y: middle.y + sin(angle - spread) * reach))
                path.addLine(to: CGPoint(x: middle.x + cos(angle + spread) * reach, y: middle.y + sin(angle + spread) * reach))
                path.closeSubpath()
            }
            ctx.fill(path, with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]), center: middle,
                                                 startRadius: reach * 0.1, endRadius: reach))
        }
        .allowsHitTesting(false)
    }
}

/// Stars rushing past, stretched by speed. One Canvas and three strokes a frame.
private struct StarStreaks: View {
    let progress: Double
    /// Further travel while a flight waits: a slow drift.
    var drift = 0.0
    /// The share of the field drawn, and how much longer the streaks stretch (`FlightGrandeur`).
    var share = 0.45
    var stretch = 1.0

    private struct Star {
        let across: Double, up: Double, depth: Double
    }

    private static let stars: [Star] = {
        var rng = SeededRandom(seed: 0x46_4C_59)  // "FLY"
        return (0..<260).map { _ in
            let angle: Double = rng.unit() * 2 * Double.pi
            let r: Double = 0.05 + 0.75 * rng.unit()
            return Star(across: cos(angle) * r, up: sin(angle) * r, depth: rng.unit())
        }
    }()

    var body: some View {
        Canvas { ctx, size in
            let middle = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let reach: Double = max(size.width, size.height) * 0.5
            let moved = FlightPath.travelled(at: progress) + drift
            let stretch: Double = 0.004 + FlightPath.speed(at: progress) * 0.035 * self.stretch
            var paths = [Path(), Path(), Path()]
            for star in Self.stars.prefix(Int(Double(Self.stars.count) * share)) {
                let raw: Double = star.depth - moved
                // 1 far away, 0 at the camera.
                let depth: Double = max(raw - raw.rounded(.down), 0.04)
                let tail: Double = min(depth + stretch, 1)
                let near = CGPoint(x: middle.x + star.across / depth * reach * 0.5, y: middle.y + star.up / depth * reach * 0.5)
                let far = CGPoint(x: middle.x + star.across / tail * reach * 0.5, y: middle.y + star.up / tail * reach * 0.5)
                let bucket = depth < 0.35 ? 0 : depth < 0.7 ? 1 : 2
                paths[bucket].move(to: far)
                paths[bucket].addLine(to: near)
            }
            let looks: [(Double, Double)] = [(0.95, 2.4), (0.65, 1.7), (0.35, 1.1)]
            for (path, look) in zip(paths, looks) {
                ctx.stroke(path, with: .color(.white.opacity(look.0)), style: StrokeStyle(lineWidth: look.1, lineCap: .round))
            }
        }
    }
}
