import Foundation

/// The meteor shower that crosses the completion screen when a week of streak stars joins into a
/// constellation. Always the same one, so its haptic (`HapticEvent.meteorShower`) can tick with
/// the meteors, and the Android port can draw and feel the same shower.
public enum MeteorShower {
    public struct Meteor: Hashable, Sendable {
        /// Where it starts, in screen widths; it drifts half a width to the left as it falls.
        public let x: Double
        /// Seconds after the shower begins.
        public let delay: TimeInterval
        /// The length of its tail, in screen heights.
        public let length: Double
    }

    /// Seconds each meteor takes from the top of the screen to the bottom.
    public static let crossing: TimeInterval = 0.9
    /// The latest a meteor can start.
    public static let spread: TimeInterval = 2.2

    public static let meteors: [Meteor] = {
        var rng = SeededRandom(seed: 7)
        return (0..<14).map { _ in
            Meteor(x: rng.unit() * 1.2, delay: rng.unit() * spread, length: 0.08 + rng.unit() * 0.1)
        }
    }()
}
