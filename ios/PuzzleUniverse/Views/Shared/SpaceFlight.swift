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

/// One flight through space, over the whole screen: see `FlightPath` for how it moves. A tap
/// skips it. With Reduce Motion it is a plain cross-fade.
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
    /// Played at take-off and on landing, or nothing (see HAPTICS.md). `launch` and `gather` last
    /// as long as the flight and end if it's skipped.
    var departure: HapticEvent?
    var arrival: HapticEvent?
    /// Called once while the screen behind is hidden, to change it unseen.
    var onHidden: () -> Void = {}
    /// Called once when the flight lands or is skipped, after `onHidden`.
    var onFinish: () -> Void = {}
}

/// Holds the flight on screen. `RootView` draws it over everything, tabs included; any screen
/// starts one with `@Environment(FlightDeck.self) var deck; deck.fly(...)`.
@MainActor
@Observable
final class FlightDeck {
    private(set) var flight: SpaceFlight?
    /// Where the bodies belong on the screen behind, in global coordinates: a flight lifts off
    /// from there and lands there. Keep it up to date if that screen changes. Without one, the
    /// flight happens in the middle of the screen.
    var place: CGRect?
    @ObservationIgnored private var wasHidden = false
    @ObservationIgnored private let haptics: Haptics

    init(haptics: Haptics? = nil) {
        self.haptics = haptics ?? .shared
    }

    func fly(_ flight: SpaceFlight, from place: CGRect? = nil) {
        // One at a time: whatever was in the air lands first.
        finish()
        self.place = place
        wasHidden = false
        self.flight = flight
        if let event = flight.departure { haptics.play(event) }
        AccessibilityNotification.Announcement([flight.title, flight.subtitle].compactMap { $0 }.joined(separator: ". ")).post()
    }

    /// The screen behind is hidden now.
    fileprivate func hide(_ id: UUID) {
        guard let flight, flight.id == id, !wasHidden else { return }
        wasHidden = true
        flight.onHidden()
    }

    /// Lands the flight, now if it's still in the air.
    func finish() {
        guard let flight else { return }
        hide(flight.id)
        self.flight = nil
        if let event = flight.departure { haptics.stop(event) }
        if let event = flight.arrival { haptics.play(event) }
        flight.onFinish()
    }

    /// An obsolete flight must not switch the screen or play its arrival.
    func cancel() {
        guard let flight else { return }
        self.flight = nil
        if let event = flight.departure { haptics.stop(event) }
        flight.onFinish()
    }

    fileprivate func finish(_ id: UUID) {
        if flight?.id == id { finish() }
    }
}

struct SpaceFlightView: View {
    let flight: SpaceFlight
    @Environment(FlightDeck.self) private var deck
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sky) private var sky
    @State private var start = Date.now

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: Self.frozenAt != nil)) { context in
                let elapsed = context.date.timeIntervalSince(start)
                let p = Self.frozenAt ?? min(max(elapsed / duration, 0), 1)
                scene(p, size: geo.size, origin: geo.frame(in: .global).origin)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { deck.finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([flight.title, flight.subtitle].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint("Skips the flight")
        .accessibilityAddTraits([.isButton, .isModal])
        .accessibilityAction { deck.finish() }
        .accessibilityIdentifier("space-flight")
        .task {
            guard Self.frozenAt == nil else { return }
            try? await Task.sleep(for: .seconds(duration * FlightPath.hidden))
            guard !Task.isCancelled else { return }
            deck.hide(flight.id)
            try? await Task.sleep(for: .seconds(duration * (1 - FlightPath.hidden)))
            guard !Task.isCancelled else { return }
            deck.finish(flight.id)
        }
    }

    private var duration: Double { reduceMotion ? FlightPath.reducedDuration : FlightPath.duration }

    @ViewBuilder
    private func scene(_ p: Double, size: CGSize, origin: CGPoint) -> some View {
        let cover = FlightPath.cover(at: p)
        ZStack {
            ZStack {
                Theme.space
                RadialGradient(colors: [sky.glow.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: max(size.width, size.height) * 0.6)
                if !reduceMotion { StarStreaks(progress: p) }
            }
            .opacity(cover)
            if reduceMotion {
                fade(p, size: size, cover: cover)
            } else {
                bodies(p, size: size, origin: origin, cover: cover)
            }
            VStack(spacing: 6) {
                Text(flight.title)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let subtitle = flight.subtitle {
                    Text(subtitle)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.75))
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
    private func bodies(_ p: Double, size: CGSize, origin: CGPoint, cover: Double) -> some View {
        switch flight.route {
        case .travel(let from, let to):
            show(to, FlightPath.arriving(at: p), size: size, origin: origin, cover: cover)
            show(from, FlightPath.departing(at: p), size: size, origin: origin, cover: cover)
        case .gather(let middle, let others):
            show(middle, FlightPath.gathering(at: p), size: size, origin: origin, cover: cover)
            ForEach(others.indices, id: \.self) { index in
                let pose = FlightPath.companion(index, of: others.count, at: p)
                let rest = Self.rest(size) * pose.scale
                others[index].view
                    .scaleEffect(rest / FlightBody.drawnSize)
                    .opacity(pose.opacity * cover)
                    .position(x: size.width * (0.5 + pose.x), y: size.height * Self.eyeLine + size.width * pose.y)
            }
        }
    }

    /// The middle of the action, a little above the middle of the screen, leaving room for words.
    private static let eyeLine = 0.42

    /// A body's size mid-flight, where a pose's scale is 1.
    private static func rest(_ size: CGSize) -> Double { min(size.width, size.height) * 0.24 }

    private func show(_ body: FlightBody, _ pose: FlightPath.Pose, size: CGSize, origin: CGPoint, cover: Double) -> some View {
        let place = deck.place
        let home = place == nil ? 0 : pose.home
        let flying = CGPoint(x: size.width * (0.5 + pose.x), y: size.height * (Self.eyeLine + pose.y))
        let resting = place.map { CGPoint(x: $0.midX - origin.x, y: $0.midY - origin.y) } ?? flying
        let across = Self.rest(size) * pose.scale * (1 - home) + (place?.width ?? 0) * home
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
    private static let frozenAt: Double? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-flight-at"), i + 1 < arguments.count { return Double(arguments[i + 1]) }
        #endif
        return nil
    }()
}

/// Stars rushing past, stretched by speed. One Canvas and three strokes a frame.
private struct StarStreaks: View {
    let progress: Double

    private struct Star {
        let across: Double, up: Double, depth: Double
    }

    private static let stars: [Star] = {
        var rng = SeededRandom(seed: 0x46_4C_59)  // "FLY"
        return (0..<130).map { _ in
            let angle: Double = rng.unit() * 2 * Double.pi
            let r: Double = 0.05 + 0.75 * rng.unit()
            return Star(across: cos(angle) * r, up: sin(angle) * r, depth: rng.unit())
        }
    }()

    var body: some View {
        Canvas { ctx, size in
            let middle = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let reach: Double = max(size.width, size.height) * 0.5
            let moved = FlightPath.travelled(at: progress)
            let stretch: Double = 0.004 + FlightPath.speed(at: progress) * 0.035
            var paths = [Path(), Path(), Path()]
            for star in Self.stars {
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
