import Foundation

// The player's sky as a place: where every reward sits in 3D, and the camera that looks around it.
// Platform-neutral on purpose. The app only paints what `SkyCamera` projects, so the Android port
// can draw the same sky, and any viewer of a `PublicSky` sees every reward in the same spot.

/// A point in the sky, in map units. The viewer stands at the origin; y is up.
public struct SkyPoint: Hashable, Sendable {
    public var x: Double, y: Double, z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static func + (a: SkyPoint, b: SkyPoint) -> SkyPoint { SkyPoint(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: SkyPoint, b: SkyPoint) -> SkyPoint { SkyPoint(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (a: SkyPoint, k: Double) -> SkyPoint { SkyPoint(a.x * k, a.y * k, a.z * k) }

    public func dot(_ o: SkyPoint) -> Double { x * o.x + y * o.y + z * o.z }
    public var length: Double { dot(self).squareRoot() }

    func cross(_ o: SkyPoint) -> SkyPoint { SkyPoint(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x) }
    /// The same direction, one unit long.
    var unit: SkyPoint { self * (1 / max(length, 1e-12)) }
}

/// A direction from the viewer, with the two directions square to it. Defined everywhere, the
/// poles included.
struct SkyFrame {
    let out: SkyPoint, right: SkyPoint, up: SkyPoint

    /// - Parameters:
    ///   - yaw: radians round the sky.
    ///   - height: -1 (straight down) to 1 (straight up). Equal steps of it cut a sphere into
    ///     rings of equal area, so even heights cover the sky evenly.
    init(yaw: Double, height: Double) {
        let flat = max(1 - height * height, 0).squareRoot()
        out = SkyPoint(flat * sin(yaw), height, flat * cos(yaw))
        right = SkyPoint(cos(yaw), 0, -sin(yaw))
        up = SkyPoint(-height * sin(yaw), flat, -height * cos(yaw))
    }
}

/// Where everything in a `PublicSky` sits: on a sphere all round the viewer, filled evenly in
/// every direction, straight up and straight down included.
///
/// Each week of a run of stars shares one patch of sky: its first day picks the patch and the
/// shape its seven stars will make, so a constellation takes form star by star and nothing moves
/// when the last one lands. (Mending a missed day can regroup the last few days' stars, because
/// it regroups the constellation itself.) A Nebula glows behind its day's star, and a Supernova
/// burns in its place. Galaxies and Superbubbles hang farther out, in directions of their own.
public struct SkyMap: Sendable {
    public struct Constellation: Hashable, Sendable {
        public let days: [DayKey]
        public let points: [SkyPoint]
        public var center: SkyPoint { SkyMap.middle(points) }
    }

    /// A Galaxy or a Superbubble: a tilted disc in the far sky, facing its own way.
    public struct Landmark: Hashable, Sendable {
        public let days: [DayKey]
        public let center: SkyPoint
        private let along: SkyPoint, across: SkyPoint, axis: SkyPoint

        /// Map units from the middle to the rim.
        public static let radius = 1.6

        /// - Parameters:
        ///   - out, right, up: the frame of the direction it hangs in.
        ///   - tilt: how far the disc leans from facing the viewer, in radians.
        ///   - turn: which way it leans.
        fileprivate init(days: [DayKey], distance: Double, out: SkyPoint, right: SkyPoint, up: SkyPoint,
                         tilt: Double, turn: Double) {
            self.days = days
            center = out * distance
            let side = up * cos(turn) - right * sin(turn)
            along = right * cos(turn) + up * sin(turn)
            across = side * cos(tilt) + out * sin(tilt)
            axis = out * cos(tilt) - side * sin(tilt)
        }

        /// A point of it: `x` and `y` in its disc, `z` along its axis, where 1 is its radius.
        public func point(_ x: Double, _ y: Double, _ z: Double) -> SkyPoint {
            center + (along * x + across * y + axis * z) * Self.radius
        }
    }

    /// What a touch can land on.
    public enum Target: Hashable, Sendable {
        case day(DayKey)
        /// Indices into `galaxies` and `starbursts`.
        case galaxy(Int), starburst(Int)
    }

    public let sky: PublicSky
    public let galaxies: [Landmark]
    public let starbursts: [Landmark]
    public let constellations: [Constellation]
    /// Where the coming stars will go, the next one first: the rest of the constellation being
    /// made, or a whole new one. Empty without a `today` (someone else's sky).
    public let upcoming: [SkyPoint]
    /// How strong the meteor shower is, 0...1: full on the day a constellation is finished, then
    /// fading over the week after it.
    public let meteorShower: Double

    private let positions: [DayKey: SkyPoint]

    /// Days a meteor shower takes to fade.
    public static let showerDays = 7

    /// How near and far rewards can be from the origin.
    static let distances = 5.6...8.0

    public init(_ sky: PublicSky, today: DayKey? = nil) {
        self.sky = sky
        galaxies = sky.galaxies.map { Self.galaxy($0) }
        starbursts = sky.starbursts.map { Self.starburst($0) }
        var positions: [DayKey: SkyPoint] = [:]
        var constellations: [Constellation] = []
        let weeks = DailyRewards.weeks(of: sky.stars)
        for week in weeks {
            let points = Self.patch(from: week[0])
            for (day, point) in zip(week, points) { positions[day] = point }
            if week.count == DailyRewards.starsPerConstellation {
                constellations.append(Constellation(days: week, points: points))
            }
        }
        // A reward on a day whose star didn't count (cleared too late) gets a patch of its own.
        for day in sky.nebulae + sky.supernovae where positions[day] == nil {
            positions[day] = Self.patch(from: day)[0]
        }
        self.positions = positions
        self.constellations = constellations

        guard let today else {
            upcoming = []
            meteorShower = 0
            return
        }
        let next = sky.stars.last == today ? today.offset(by: 1) : today
        if let week = weeks.last, week.count < DailyRewards.starsPerConstellation, week.last == next.offset(by: -1) {
            upcoming = Array(Self.patch(from: week[0])[week.count...])
        } else {
            upcoming = Self.patch(from: next)
        }
        let age = constellations.last?.days.last.map { today.dayNumber - $0.dayNumber } ?? Self.showerDays
        meteorShower = (0..<Self.showerDays).contains(age) ? 1 - Double(age) / Double(Self.showerDays) : 0
    }

    /// Where a day's reward sits, if it earned one.
    public func position(of day: DayKey) -> SkyPoint? { positions[day] }

    /// The constellation a day's star belongs to, if it's finished.
    public func constellation(containing day: DayKey) -> Constellation? {
        constellations.first { $0.days.contains(day) }
    }

    /// The days that earned anything, oldest first.
    public var days: [DayKey] { positions.keys.sorted() }

    /// Where to look first: the patch with the newest reward, or where the first star will go.
    public var home: SkyPoint {
        guard let newest = days.last else { return Self.middle(upcoming) }
        let patch = DailyRewards.weeks(of: sky.stars).last { $0.contains(newest) }.map { Self.patch(from: $0[0]) }
        return Self.middle(patch ?? positions[newest].map { [$0] } ?? [])
    }

    fileprivate static func middle(_ points: [SkyPoint]) -> SkyPoint {
        guard !points.isEmpty else { return SkyPoint(0, 0, distances.lowerBound) }
        return points.reduce(SkyPoint(0, 0, 0), +) * (1 / Double(points.count))
    }

    /// The day whose reward shows nearest to a touch, within `reach` screen points of it (or
    /// anywhere on a Supernova's burst). Nil when the touch lands on empty sky.
    public func day(atX x: Double, y: Double, through lens: SkyLens, reach: Double = 28) -> DayKey? {
        let bursts = Set(sky.supernovae)
        var best: (day: DayKey, distance: Double)?
        for (day, point) in positions {
            guard let spot = lens.spot(point) else { continue }
            let distance = ((spot.x - x) * (spot.x - x) + (spot.y - y) * (spot.y - y)).squareRoot()
            guard distance <= max(reach, bursts.contains(day) ? spot.scale * 0.45 : 0) else { continue }
            // Ties go to the newer day, so the answer never depends on dictionary order.
            if best.map({ distance < $0.distance || (distance == $0.distance && day > $0.day) }) ?? true {
                best = (day, distance)
            }
        }
        return best?.day
    }

    /// A Nebula sits a little behind its day's star.
    public func nebulaCenter(of day: DayKey) -> SkyPoint? {
        positions[day].map { $0 * (1 + 0.9 / $0.length) }
    }

    /// What a touch lands on: a day's reward first, then the Galaxy or Superbubble under it.
    public func target(atX x: Double, y: Double, through lens: SkyLens) -> Target? {
        if let day = day(atX: x, y: y, through: lens) { return .day(day) }
        var best: (target: Target, distance: Double)?
        func consider(_ landmark: Landmark, _ target: Target) {
            guard let spot = lens.spot(landmark.center) else { return }
            let distance = ((spot.x - x) * (spot.x - x) + (spot.y - y) * (spot.y - y)).squareRoot()
            guard distance <= max(28, spot.scale * Landmark.radius * 0.8), distance < (best?.distance ?? .infinity) else { return }
            best = (target, distance)
        }
        for (index, galaxy) in galaxies.enumerated() { consider(galaxy, .galaxy(index)) }
        for (index, starburst) in starbursts.enumerated() { consider(starburst, .starburst(index)) }
        return best?.target
    }

    // MARK: Layout

    /// The direction that something starting on `day` hangs in. Each day turns the sky by the same
    /// step, chosen so that the weeks of a streak land far apart and evenly all over the sphere,
    /// a month or a year of them, and so do streaks that break and start again.
    static func frame(for day: DayKey, yawOffset: Double = 0, heightOffset: Double = 0) -> SkyFrame {
        func fraction(_ v: Double) -> Double { v - v.rounded(.down) }
        let number = Double(day.dayNumber)
        return SkyFrame(yaw: 2 * Double.pi * fraction(number * 0.9767283029622752 + yawOffset),
                        height: -1 + 2 * fraction(number * 0.03254212671758213 + heightOffset))
    }

    // The offsets keep Galaxies and Superbubbles between their season's constellations, and apart
    // from each other, rather than behind them.
    private static func galaxy(_ days: [DayKey]) -> Landmark {
        landmark(days, in: frame(for: days[0], yawOffset: 0.775, heightOffset: 0.075),
                 seed: 0x4741_4C41_5859, tilts: 0.85...1.2)  // "GALAXY"
    }

    /// Seen nearly edge-on, so its plumes rise clear of its disc.
    private static func starburst(_ days: [DayKey]) -> Landmark {
        landmark(days, in: frame(for: days[0], heightOffset: 0.75),
                 seed: 0x4255_5253_54, tilts: 1.15...1.35)  // "BURST"
    }

    /// Hangs a group of seven where its first day puts it.
    private static func landmark(_ days: [DayKey], in frame: SkyFrame, seed: UInt64,
                                 tilts: ClosedRange<Double>) -> Landmark {
        var rng = SeededRandom(seed: Seeds.combine(seed, UInt64(bitPattern: Int64(days[0].dayNumber))))
        let tilt = tilts.lowerBound + rng.unit() * (tilts.upperBound - tilts.lowerBound)
        return Landmark(days: days, distance: 9, out: frame.out, right: frame.right, up: frame.up,
                        tilt: tilt, turn: rng.unit() * .pi)
    }

    private static let shapeSeed: UInt64 = 0x534B_5953_4841_5045  // "SKYSHAPE"

    /// The seven places of the week that starts on `first`: a random walk that reads as a
    /// constellation (stars apart, lines uncrossed), laid on the patch of sky the day picks.
    /// Each star is also nearer or farther than the next, so the shape shifts as you travel.
    static func patch(from first: DayKey) -> [SkyPoint] {
        let frame = Self.frame(for: first)
        let depth = Double(first.dayNumber) / Double(DailyRewards.starsPerConstellation) * 0.6180339887498949
        let distance = distances.lowerBound + (distances.upperBound - distances.lowerBound) * (depth - depth.rounded(.down))
        return shape(seed: Seeds.combine(shapeSeed, UInt64(bitPattern: Int64(first.dayNumber)))).map {
            frame.out * (distance + $0.z) + frame.right * $0.x + frame.up * $0.y
        }
    }

    /// Seven points around the origin; z is depth. Tries a few walks and keeps the first tidy one.
    static func shape(seed: UInt64) -> [SkyPoint] {
        var rng = SeededRandom(seed: seed)
        var points: [SkyPoint] = []
        for _ in 0..<40 {
            var heading = rng.unit() * 2 * .pi
            points = [SkyPoint(0, 0, 0)]
            for i in 1..<DailyRewards.starsPerConstellation {
                if i > 1 { heading += (rng.unit() * 2 - 1) * 1.25 }
                let step = 0.5 + rng.unit() * 0.45
                points.append(points[i - 1] + SkyPoint(cos(heading) * step, sin(heading) * step, 0))
            }
            let middle = points.reduce(SkyPoint(0, 0, 0), +) * (1 / Double(points.count))
            points = points.map { $0 - middle }
            let tidy = isTidy(points)
            points = points.map { $0 + SkyPoint(0, 0, (rng.unit() * 2 - 1) * 0.7) }
            if tidy { break }
        }
        return points
    }

    private static func isTidy(_ p: [SkyPoint]) -> Bool {
        func side(_ a: SkyPoint, _ b: SkyPoint, _ c: SkyPoint) -> Double {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        for i in p.indices {
            if p[i].length > 1.6 { return false }
            for j in 0..<i where (p[i] - p[j]).length < 0.45 { return false }
        }
        for i in 0..<(p.count - 1) {
            for j in (i + 1)..<(p.count - 1) {
                let a = p[i], b = p[i + 1], c = p[j], d = p[j + 1]
                if side(a, b, c) * side(a, b, d) < 0, side(c, d, a) * side(c, d, b) < 0 { return false }
            }
        }
        return true
    }
}

/// Where the viewer looks, which way is up on the screen, and how far they have travelled.
///
/// There is no horizon and no pole in space, so this holds directions rather than angles: every
/// turn is made from the current view, and works the same wherever it points.
public struct SkyCamera: Hashable, Sendable {
    /// One unit long and square to each other.
    public private(set) var forward: SkyPoint, up: SkyPoint
    /// Map units along the view: forward is positive, stepping back shows more of the sky.
    public var travel: Double { didSet { travel = Self.clamp(travel, Self.travels) } }

    var right: SkyPoint { up.cross(forward) }

    /// Never far enough to reach a reward (the nearest is about 4.9 away).
    public static let travels = -3.0...3.0
    /// Field of view across the screen's short side.
    static let halfView = 26 * Double.pi / 180

    /// Rounding is tidied away here, so no number of turns can bend the view.
    private init(forward: SkyPoint, up: SkyPoint, travel: Double) {
        self.forward = forward.unit
        self.up = (up - self.forward * up.dot(self.forward)).unit
        self.travel = Self.clamp(travel, Self.travels)
    }

    /// Radians round the sky, and up from the middle of it.
    public init(yaw: Double = 0, pitch: Double = 0, travel: Double = 0) {
        let sy = sin(yaw), cy = cos(yaw), sp = sin(pitch), cp = cos(pitch)
        self.init(forward: SkyPoint(cp * sy, sp, cp * cy), up: SkyPoint(-sp * sy, cp, -sp * cy), travel: travel)
    }

    /// Looking straight at a point.
    public init(lookingAt p: SkyPoint, travel: Double = 0) {
        self.init(yaw: atan2(p.x, p.z), pitch: atan2(p.y, (p.x * p.x + p.z * p.z).squareRoot()), travel: travel)
    }

    static func clamp(_ v: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(v, range.lowerBound), range.upperBound)
    }

    /// Screen points per radian at the middle of a view of this size.
    public static func focal(width: Double, height: Double) -> Double {
        max(min(width, height), 1) / 2 / tan(halfView)
    }

    /// The camera turned towards its own right and up, in radians, about one axis.
    public func turned(right a: Double, up b: Double) -> SkyCamera {
        let angle = (a * a + b * b).squareRoot()
        guard angle > 1e-12 else { return self }
        let side = right * (a / angle) + up * (b / angle)
        let turnedSide = side * cos(angle) - forward * sin(angle)
        return SkyCamera(forward: forward * cos(angle) + side * sin(angle),
                         up: up + (turnedSide - side) * (b / angle), travel: travel)
    }

    /// The turn, in radians to its own right and up, that faces a direction the short way.
    private func turn(to direction: SkyPoint) -> (right: Double, up: Double) {
        let ahead = direction.dot(forward), a = direction.dot(right), b = direction.dot(up)
        let across = (a * a + b * b).squareRoot()
        // Straight ahead, or straight behind, where every way round is as short.
        guard across > 1e-9 else { return (ahead < 0 ? .pi : 0, 0) }
        let angle = atan2(across, ahead)
        return (a / across * angle, b / across * angle)
    }

    /// This camera turned the short way to look straight at a point.
    public func facing(_ p: SkyPoint, travel: Double) -> SkyCamera {
        let turn = self.turn(to: p.unit)
        var camera = turned(right: turn.right, up: turn.up)
        camera.travel = travel
        return camera
    }

    /// The camera after dragging the sky with a finger: what's under the finger follows it.
    public func dragged(dx: Double, dy: Double, focal: Double) -> SkyCamera {
        turned(right: -dx / focal, up: dy / focal)
    }

    /// The camera after pinching: spreading the fingers travels forward.
    public func pinched(by magnification: Double) -> SkyCamera {
        var camera = self
        camera.travel = travel + log2(max(magnification, 0.01)) * 2.4
        return camera
    }

    /// A part-way camera, turning the short way. `t` is 0...1.
    public func moved(toward other: SkyCamera, _ t: Double) -> SkyCamera {
        guard t > 0 else { return self }
        guard t < 1 else { return other }
        let turn = self.turn(to: other.forward)
        let arrived = turned(right: turn.right, up: turn.up)
        // What's left once both face the same way: how far the other leans over.
        let lean = atan2(other.up.dot(arrived.right), other.up.dot(arrived.up)) * t
        let part = turned(right: turn.right * t, up: turn.up * t)
        return SkyCamera(forward: part.forward, up: part.up * cos(lean) + part.right * sin(lean),
                         travel: travel + (other.travel - travel) * t)
    }

    /// A camera set up to project many points into one view.
    public func lens(width: Double, height: Double) -> SkyLens { SkyLens(camera: self, width: width, height: height) }
}

/// Projects points of the sky onto a view.
public struct SkyLens: Sendable {
    public struct Spot: Hashable, Sendable {
        public let x: Double, y: Double
        /// Screen points per map unit at this depth: nearer things are bigger.
        public let scale: Double
    }

    private let forward: SkyPoint, right: SkyPoint, up: SkyPoint, eye: SkyPoint
    private let focal: Double, width: Double, height: Double

    init(camera: SkyCamera, width: Double, height: Double) {
        forward = camera.forward
        right = camera.right
        up = camera.up
        eye = forward * camera.travel
        focal = SkyCamera.focal(width: width, height: height)
        self.width = width
        self.height = height
    }

    /// Where a point shows, or nil when it's behind the viewer.
    public func spot(_ p: SkyPoint) -> Spot? {
        let q = p - eye
        let depth = q.dot(forward)
        guard depth > 0.3 else { return nil }
        let scale = focal / depth
        return Spot(x: width / 2 + q.dot(right) * scale, y: height / 2 - q.dot(up) * scale, scale: scale)
    }

    /// Whether a disc of `radius` map units around a spot touches the view.
    public func shows(_ spot: Spot, radius: Double) -> Bool {
        let r = radius * spot.scale
        return spot.x > -r && spot.x < width + r && spot.y > -r && spot.y < height + r
    }
}

/// The camera over time: resting, coasting after a flick, or flying to a reward. Closed-form, so
/// the view asks for the camera at a moment and nothing needs stepping.
public struct SkyMotion: Hashable, Sendable {
    private enum Kind: Hashable, Sendable {
        case rest
        /// Radians a second to the view's right and up at the start; it dies away.
        case coast(right: Double, up: Double)
        case fly(to: SkyCamera, seconds: Double)
    }

    private let from: SkyCamera
    private let kind: Kind
    private let start: Double

    /// How fast a coast dies away, per second, and how long until it counts as over.
    private static let drag = 3.2
    private static let coastSeconds = 1.8

    private init(from: SkyCamera, kind: Kind, start: Double) {
        self.from = from
        self.kind = kind
        self.start = start
    }

    public static func rest(_ camera: SkyCamera) -> SkyMotion { SkyMotion(from: camera, kind: .rest, start: 0) }

    /// Carries on from a flick of `dx`, `dy` screen points a second.
    public static func coast(_ camera: SkyCamera, dx: Double, dy: Double, focal: Double, at time: Double) -> SkyMotion {
        let limit = 4.0
        return SkyMotion(from: camera, kind: .coast(right: SkyCamera.clamp(-dx / focal, -limit...limit),
                                                    up: SkyCamera.clamp(dy / focal, -limit...limit)), start: time)
    }

    public static func fly(from: SkyCamera, to: SkyCamera, at time: Double, seconds: Double = 1.1) -> SkyMotion {
        SkyMotion(from: from, kind: .fly(to: to, seconds: seconds), start: time)
    }

    public func camera(at time: Double) -> SkyCamera {
        let t = max(time - start, 0)
        switch kind {
        case .rest:
            return from
        case .coast(let right, let up):
            let glide = (1 - exp(-Self.drag * min(t, Self.coastSeconds))) / Self.drag
            return from.turned(right: right * glide, up: up * glide)
        case .fly(let to, let seconds):
            let p = min(t / seconds, 1)
            return from.moved(toward: to, p * p * (3 - 2 * p))
        }
    }
}
