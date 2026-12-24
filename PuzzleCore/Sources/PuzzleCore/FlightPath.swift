import Foundation

/// How a flight through space from one body to another moves, as pure functions of its progress
/// (0 at take-off, 1 on landing). The app only draws what these say, so the Android port can fly
/// the same way.
///
/// The body the player leaves lifts from its place on the screen, sweeps past the camera and is
/// gone; stars stretch into streaks; the next one grows out of the distance and settles into
/// that same place.
public enum FlightPath {
    /// Seconds from take-off to landing.
    public static let duration = 2.8
    /// Seconds for the plain cross-fade that Reduce Motion gets instead.
    public static let reducedDuration = 1.4
    /// When the screen behind is fully hidden, so it can change unseen.
    public static let hidden = 0.5
    /// When the body left behind sweeps closest past the camera.
    public static let passing = 0.47
    /// The moment of arrival: the new body has grown to full size, the words show and nothing
    /// moves on. A flight that waits for a tap (a league promotion) stops here until the player
    /// taps; the rest is the landing.
    public static let held = 0.74
    /// Seconds for a journey, the first, grander flight to a level or league: the whole screen
    /// lifts into space and flies away, and the next one flies back in. Every step is the same
    /// function of progress as a flight's, only slower.
    public static let journeyDuration = 4.4

    /// Where a body is and how it looks.
    public struct Pose: Hashable, Sendable {
        /// From the middle of the screen, in screen widths and heights.
        public var x = 0.0, y = 0.0
        /// Its size, where 1 is its size at rest mid-flight.
        public var scale = 1.0
        public var opacity = 1.0
        /// How far it has settled into its place on the screen behind: 0 in flight, 1 in place.
        public var home = 0.0
    }

    /// Eases from 0 to 1 between two moments.
    public static func ease(_ p: Double, _ from: Double, _ to: Double) -> Double {
        let t = min(max((p - from) / (to - from), 0), 1)
        return t * t * (3 - 2 * t)
    }

    public static func departing(at p: Double) -> Pose {
        let pass = min(max((p - 0.18) / 0.37, 0), 1)
        let sweep = pass * pass
        return Pose(x: -0.75 * sweep, y: 0.5 * sweep, scale: 1.25 + 6 * sweep,
                    opacity: 1 - ease(p, 0.40, 0.54), home: 1 - ease(p, 0, 0.20))
    }

    public static func arriving(at p: Double) -> Pose {
        Pose(scale: 0.03 + 1.87 * ease(p, 0.34, 0.72), opacity: ease(p, 0.34, 0.42), home: ease(p, 0.84, 1))
    }

    /// The body at the middle of a gathering: it lifts, grows and comes back to its place.
    public static func gathering(at p: Double) -> Pose {
        Pose(scale: 1.5, home: 1 - ease(p, 0, 0.22) * (1 - ease(p, 0.84, 1)))
    }

    /// One of the `count` bodies that join a gathering: they come out from the middle, circle it
    /// and go back in. `x` and `y` are both in screen widths.
    public static func companion(_ index: Int, of count: Int, at p: Double) -> Pose {
        let out = ease(p, 0.18, 0.42) * (1 - ease(p, 0.74, 0.86))
        let turn = Double(index) / Double(max(count, 1)) + 0.62 * ease(p, 0.18, 0.72)
        let angle = (turn - 0.25) * 2 * Double.pi
        return Pose(x: 0.34 * out * cos(angle), y: 0.34 * out * sin(angle), scale: 0.3 + 0.4 * out, opacity: out)
    }

    /// How much of the screen behind is hidden by space.
    public static func cover(at p: Double) -> Double { ease(p, 0, 0.16) * (1 - ease(p, 0.86, 1)) }

    /// How visible the words on arrival are.
    public static func words(at p: Double) -> Double { ease(p, 0.58, 0.68) * (1 - ease(p, 0.88, 0.96)) }

    /// How far the stars have moved past, and how fast they are moving.
    public static func travelled(at p: Double) -> Double { 2.6 * ease(p, 0.06, 0.72) }
    public static func speed(at p: Double) -> Double {
        let t = min(max((p - 0.06) / 0.66, 0), 1)
        return 2.6 / 0.66 * 6 * t * (1 - t)
    }

    /// How the whole screen moves on a journey. It tilts back and lifts into space, rushes away
    /// into the distance and is gone before the screen behind changes; after the arrival the new
    /// screen flies back in from the distance and settles. `scale` 1 is the screen as it is.
    public struct ScreenPose: Hashable, Sendable {
        public var scale = 1.0
        /// Tipped back, in degrees about the horizontal axis.
        public var tilt = 0.0
        /// Up the screen, in screen heights.
        public var lift = 0.0
        public var opacity = 1.0
        /// Rounded corners, in points at full size: the screen reads as a card in space.
        public var corner = 0.0

        /// The screen at rest unless told otherwise. Public so the app can use it too.
        public init(scale: Double = 1, tilt: Double = 0, lift: Double = 0,
                    opacity: Double = 1, corner: Double = 0) {
            self.scale = scale
            self.tilt = tilt
            self.lift = lift
            self.opacity = opacity
            self.corner = corner
        }
    }

    public static func screen(at p: Double) -> ScreenPose {
        if p < hidden {
            let rise = ease(p, 0.02, 0.22), away = ease(p, 0.20, 0.46)
            let size = (1 - 0.38 * rise) * (1 - 0.97 * away * away)
            return ScreenPose(scale: size, tilt: 28 * rise, lift: 0.05 * rise + 0.12 * away,
                              opacity: 1 - ease(p, 0.38, 0.47), corner: 44 * rise)
        }
        let back = ease(p, 0.78, 0.98)
        return ScreenPose(scale: 0.03 + 0.97 * back * back, tilt: 28 * (1 - back), lift: 0.12 * (1 - back),
                          opacity: ease(p, 0.78, 0.84), corner: 44 * (1 - back))
    }
}

/// How grand a flight is, from 0 (the first step up a ladder) to 1 (its top). Higher steps draw
/// more stars and longer streaks, a stronger glow and gentle rings around the new body.
/// The same bounded profile also scales semantic haptics and existing music playback.
public struct FlightGrandeur: Hashable, Sendable {
    public let level: Double

    public init(_ level: Double) { self.level = min(max(level.isFinite ? level : 0, 0), 1) }

    /// The `step`th of `count` steps up (from 0): the first is 0, the last 1.
    public init(step: Int, of count: Int) { self.init(count > 1 ? Double(step) / Double(count - 1) : 1) }

    public static let quiet = FlightGrandeur(0)

    public static func difficulty(_ difficulty: Difficulty) -> Self {
        Self(step: Difficulty.allCases.firstIndex(of: difficulty) ?? 0, of: Difficulty.allCases.count)
    }

    public static func league(_ league: League) -> Self {
        Self(step: League.allCases.firstIndex(of: league) ?? 0, of: League.allCases.count)
    }

    /// Promotions climb from Comet upwards, while the standalone rank ladder includes Asteroid.
    public static func promotion(_ league: League) -> Self {
        Self(step: max(0, (League.allCases.firstIndex(of: league) ?? 0) - 1), of: League.allCases.count - 1)
    }

    /// A new destination deepens anticipation along the route, not on ordinary map browsing.
    public static func traverse(system: Int, of count: Int) -> Self {
        let route = Self(step: system, of: count)
        return Self(0.45 + 0.4 * route.level)
    }

    /// A completed voyage is the grandest Odyssey milestone; next departure grows gradually.
    public static let voyageComplete = Self(1)
    public static func nextVoyage(completed: Int) -> Self {
        Self(0.45 + 0.1 * Double(min(max(completed, 0), 5)))
    }

    public func stronger(than other: Self) -> Self { Self(max(level, other.level)) }

    /// Bounded time envelope. Less motion always has the same short cross-fade.
    public func duration(journey: Bool, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return FlightPath.reducedDuration }
        return journey ? FlightPath.journeyDuration * (0.72 + 0.28 * level)
            : FlightPath.duration * (0.72 + 0.28 * level)
    }

    /// Existing soundtrack only: begin gently, swell on approach; never amplify above the
    /// player's own volume. Landing or cancellation restores ordinary playback.
    public func musicGain(approaching: Bool) -> Double {
        approaching ? 0.72 + 0.28 * level : 0.52 + 0.20 * level
    }

    public var confettiCount: Int { 24 + Int((66 * level).rounded()) }
    public var confettiSeconds: Double { 2.2 + 2.4 * level }
    public var hapticGain: Double { 0.60 + 0.40 * level }

    /// The share of the star field drawn.
    public var stars: Double { 0.45 + 0.55 * level }
    /// How much longer the streaks stretch.
    public var streaks: Double { 1 + 0.9 * level }
    /// The glow behind the action.
    public var glow: Double { 0.35 + 0.45 * level }
    /// A softly fading coloured halo, never a full-screen white flash.
    public var arrivalHalo: Double { 0.38 * level }
    /// Rings that pulse out from the new body once it has arrived.
    public var rings: Int { Int((3 * level).rounded()) }
    /// Rays turning behind the new body once it has arrived; none on the lower steps.
    public var rays: Double { max(0, (level - 0.3) / 0.7) }
    /// From here up the arrival is felt as a celebration of its own.
    public var isGrand: Bool { level >= 0.5 }
}
