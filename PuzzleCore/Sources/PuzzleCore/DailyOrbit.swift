import Foundation

/// Where a level's five dailies sit: evenly spaced on a ring around a sun (the level's body), first at the top and
/// then clockwise, so five always looks deliberate. Pure geometry with no UI types, so the app
/// only places what it measured and the Android port can lay out the same orbit.
///
/// Each puzzle is a planet with its name underneath. The ring grows just enough to keep names,
/// planets and sun apart, whatever the text size and however long the names are.
public struct DailyOrbit: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public var x: Double, y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// The planets' centres, clockwise from the top.
    public let planets: [Point]
    public let sun: Point
    /// The ring's centre. The sun hangs a little below it, clear of the top planet's name.
    public let center: Point
    public let radiusX: Double
    public let radiusY: Double
    public let width: Double
    public let height: Double

    /// How big things are drawn for the screen at hand.
    public struct Fit: Hashable, Sendable {
        /// A planet's diameter.
        public let planet: Double
        /// The diameter of the body in the middle, or nil to go by text size (see `DailyLadder`).
        public let body: Double?
        /// How tall the orbit should be, or nil to stay as low as its names allow.
        public let height: Double?

        /// Short screens keep the orbit low so everything fits. Tall ones give it more of the
        /// height, with bigger planets and a body that fills the space between the names.
        /// - Parameters:
        ///   - width: the orbit's width.
        ///   - room: the height of the page it's on.
        ///   - sharing: whether a cleared level's extras need part of that height too.
        public init(width: Double, room: Double, sharing: Bool = false) {
            guard room >= 720, width > 0 else {
                planet = 60
                body = nil
                height = nil
                return
            }
            planet = width >= 380 ? 72 : 64
            body = min(max(width - 2 * DailyOrbit.nameWidth(in: width) - 12, 80), 150)
            height = room * (sharing ? 0.35 : 0.43)
        }
    }

    /// Clear space between neighbours.
    static let gap = 8.0
    /// How far below the ring's centre the sun hangs, in vertical radii.
    static let sunDrop = 0.1

    /// The widest a planet's name may be in an orbit `width` wide.
    public static func nameWidth(in width: Double) -> Double { min(width * 0.32, 124) }

    /// A planet's angle in radians, clockwise from the x axis (y runs down).
    public static func angle(_ index: Int) -> Double {
        (-90 + 360 / Double(DailyChallenge.setSize) * Double(index)) * .pi / 180
    }

    /// - Parameters:
    ///   - planet: a planet's diameter.
    ///   - sun: the sun's diameter.
    ///   - cells: each planet's height with its name, clockwise from the top.
    ///   - height: how tall to be, if names and shape allow (see `Fit`).
    public init(width: Double, planet: Double, sun: Double, cells: [Double], height target: Double? = nil) {
        precondition(cells.count == DailyChallenge.setSize, "an orbit holds one level's set")
        // From a planet's centre down to the end of its name.
        let below = cells.map { $0 - planet / 2 }
        let points = (0..<cells.count).map { Self.angle($0) }
        // Side names reach the edges and no further.
        let radiusX = max(0, (width - Self.nameWidth(in: width)) / 2 / cos(points[1]))
        // The top name clears the sun, and each side name clears the planet below it.
        let topAndSun = (below[0] + Self.gap + sun / 2) / (1 + Self.sunDrop)
        let sides = (max(below[1], below[4]) + Self.gap + planet / 2) / (sin(points[2]) - sin(points[1]))
        // Without a height to fill: narrow phones are short too, so their orbit is flatter.
        var preferred = radiusX * (width < 345 ? 0.7 : 0.95)
        if let target {
            // A little taller than round at most: past that it stops reading as a ring.
            preferred = min((target - planet / 2 - max(below[2], below[3])) / (1 + sin(points[2])), radiusX * 1.15)
        }
        let radiusY = max(topAndSun, sides, preferred)

        let center = Point(x: width / 2, y: radiusY + planet / 2)
        planets = points.map { Point(x: center.x + radiusX * cos($0), y: center.y + radiusY * sin($0)) }
        self.sun = Point(x: center.x, y: center.y + Self.sunDrop * radiusY)
        self.center = center
        self.radiusX = radiusX
        self.radiusY = radiusY
        self.width = width
        height = zip(planets, below).map { $0.y + $1 }.max() ?? 0
    }
}

/// Puzzles in lines of four or five, each line centred.
public enum CenteredLines {
    /// How many go on each line, first to last, with at most `most` on one. Lines are full but
    /// for the last, which is never a single one if that can be helped: slightly shorter lines
    /// are tried first, then the line above gives one up.
    public static func split(_ count: Int, most: Int) -> [Int] {
        guard count > 0, most > 0 else { return [] }
        func lines(_ length: Int) -> [Int] {
            let full = Array(repeating: length, count: count / length)
            return count % length == 0 ? full : full + [count % length]
        }
        guard count > most, most > 2, count % most == 1 else { return lines(most) }
        if most > 4, count % (most - 1) != 1 { return lines(most - 1) }
        var split = lines(most)
        split[split.count - 2] -= 1
        split[split.count - 1] += 1
        return split
    }
}
