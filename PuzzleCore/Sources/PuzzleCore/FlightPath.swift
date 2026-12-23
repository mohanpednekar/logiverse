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
    static func ease(_ p: Double, _ from: Double, _ to: Double) -> Double {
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
        Pose(scale: 0.03 + 1.87 * ease(p, 0.34, 0.78), opacity: ease(p, 0.34, 0.42), home: ease(p, 0.84, 1))
    }

    /// The body at the middle of a gathering: it lifts, grows and comes back to its place.
    public static func gathering(at p: Double) -> Pose {
        Pose(scale: 1.5, home: 1 - ease(p, 0, 0.22) * (1 - ease(p, 0.84, 1)))
    }

    /// One of the `count` bodies that join a gathering: they come out from the middle, circle it
    /// and go back in. `x` and `y` are both in screen widths.
    public static func companion(_ index: Int, of count: Int, at p: Double) -> Pose {
        let out = ease(p, 0.18, 0.42) * (1 - ease(p, 0.74, 0.86))
        let turn = Double(index) / Double(max(count, 1)) + 0.62 * ease(p, 0.18, 0.86)
        let angle = (turn - 0.25) * 2 * Double.pi
        return Pose(x: 0.34 * out * cos(angle), y: 0.34 * out * sin(angle), scale: 0.3 + 0.4 * out, opacity: out)
    }

    /// How much of the screen behind is hidden by space.
    public static func cover(at p: Double) -> Double { ease(p, 0, 0.16) * (1 - ease(p, 0.86, 1)) }

    /// How visible the words on arrival are.
    public static func words(at p: Double) -> Double { ease(p, 0.58, 0.68) * (1 - ease(p, 0.88, 0.96)) }

    /// How far the stars have moved past, and how fast they are moving.
    public static func travelled(at p: Double) -> Double { 2.6 * ease(p, 0.06, 0.80) }
    public static func speed(at p: Double) -> Double {
        let t = min(max((p - 0.06) / 0.74, 0), 1)
        return 2.6 / 0.74 * 6 * t * (1 - t)
    }
}
