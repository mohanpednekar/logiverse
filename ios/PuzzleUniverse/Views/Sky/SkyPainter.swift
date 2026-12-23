import PuzzleCore
import SwiftUI

/// Paints one frame of the sky: what `SkyLens` shows of a `SkyMap`. Light adds up, so nothing
/// needs sorting by depth. Far or off-screen things are skipped or drawn simply, which keeps a
/// sky with years of rewards cheap.
struct SkyPainter {
    let map: SkyMap
    let theme: Sky
    let lens: SkyLens
    /// Seconds, for twinkling and meteors; nil keeps everything still.
    let time: Double?
    let selection: SkyView.Selection?

    func paint(in base: GraphicsContext, size: CGSize) {
        base.fill(Path(CGRect(origin: .zero, size: size)),
                  with: .linearGradient(Gradient(colors: [theme.top, theme.bottom]), startPoint: .zero,
                                        endPoint: CGPoint(x: 0, y: size.height)))
        var ctx = base
        ctx.blendMode = .plusLighter
        paintGlow(in: ctx)
        paintDust(in: ctx)
        for day in map.sky.nebulae { paintNebula(day, in: ctx) }
        paintConstellations(in: ctx)
        paintUpcoming(in: ctx)
        let bursts = Set(map.sky.supernovae)
        for day in map.sky.stars where !bursts.contains(day) { paintStar(day, in: ctx) }
        for day in map.sky.supernovae { paintSupernova(day, in: ctx) }
        paintSelection(in: ctx)
        paintMeteors(in: ctx)
    }

    // MARK: Backdrop

    /// The chosen sky's own glow, hung in one direction so it turns with the view.
    private func paintGlow(in ctx: GraphicsContext) {
        guard theme.glow != .clear, let spot = lens.spot(SkyPoint(8, 9, 8)), lens.shows(spot, radius: 11) else { return }
        glow(ctx, spot, radius: 11 * spot.scale, [(theme.glow.opacity(0.32), 0), (theme.glow.opacity(0.12), 0.5), (theme.glow.opacity(0), 1)])
    }

    private struct Dust {
        let point: SkyPoint
        /// 0..<4, faint to bright.
        let brightness: Int
    }

    /// Faint background stars at many depths, half of them along a band like the Milky Way.
    /// They're smaller and dimmer than any earned star, and never glow.
    private static let dust: [[Dust]] = {
        var rng = SeededRandom(seed: 0x44_55_53_54)  // "DUST"
        var groups = [[Dust]](repeating: [], count: 8)
        let tilt = 0.9
        for i in 0..<1500 {
            let around: Double = rng.unit() * 2 * Double.pi
            let anywhere: Double = rng.unit()
            let bell: Double = anywhere + rng.unit() + rng.unit()
            let height: Double = i < 700 ? (bell - 1.5) * 0.35 : anywhere * 2 - 1
            let flat = (1 - height * height).squareRoot()
            let x = cos(around) * flat, z = sin(around) * flat
            let tiltedX: Double = x * cos(tilt) - height * sin(tilt)
            let tiltedY: Double = x * sin(tilt) + height * cos(tilt)
            let direction = SkyPoint(tiltedX, tiltedY, z)
            let brightness = rng.int(below: 4)
            let distance: Double = 10 + rng.unit() * 10
            groups[brightness * 2 + i % 2].append(Dust(point: direction * distance, brightness: brightness))
        }
        return groups
    }()

    private func paintDust(in ctx: GraphicsContext) {
        for (index, group) in Self.dust.enumerated() {
            guard let brightness = group.first?.brightness else { continue }
            let r = 0.45 + Double(brightness) * 0.22
            var path = Path()
            for dust in group {
                guard let spot = lens.spot(dust.point), lens.shows(spot, radius: 0) else { continue }
                path.addEllipse(in: CGRect(x: spot.x - r, y: spot.y - r, width: r * 2, height: r * 2))
            }
            let twinkle = wave(speed: 0.7 + Double(index) * 0.13, phase: Double(index), swing: 0.15)
            let light: Double = 0.20 + Double(brightness) * 0.12
            ctx.fill(path, with: .color(theme.star.opacity(light * twinkle)))
        }
    }

    // MARK: Rewards

    private static func rng(_ day: DayKey, _ salt: UInt64) -> SeededRandom {
        SeededRandom(seed: Seeds.combine(UInt64(bitPattern: Int64(day.dayNumber)), salt))
    }

    private static let clouds: [Color] = [
        Color(red: 0.75, green: 0.35, blue: 1.0), Color(red: 1.0, green: 0.35, blue: 0.70),
        Color(red: 0.30, green: 0.55, blue: 1.0), Color(red: 0.25, green: 0.85, blue: 0.85),
    ]

    /// A cloud of a few overlapping puffs in two colours, spread in depth so it shifts as you move.
    private func paintNebula(_ day: DayKey, in ctx: GraphicsContext) {
        guard let center = map.nebulaCenter(of: day), let middle = lens.spot(center),
              lens.shows(middle, radius: 2.2) else { return }
        var rng = Self.rng(day, 1)
        let colors = [Self.clouds[rng.int(below: 4)], Self.clouds[rng.int(below: 4)]]
        // Too small to make out its puffs: one soft cloud does.
        if middle.scale < 26 {
            cloud(ctx, middle, radius: 1.5 * middle.scale, colors[0], strength: 0.42)
            return
        }
        for i in 0..<6 {
            let x: Double = rng.unit() * 1.5 - 0.75
            let y: Double = rng.unit() * 1.5 - 0.75
            let z: Double = rng.unit() * 1.5 - 0.75
            let offset = SkyPoint(x, y, z)
            let radius: Double = 0.55 + rng.unit() * 0.75
            guard let spot = lens.spot(center + offset), lens.shows(spot, radius: radius) else { continue }
            cloud(ctx, spot, radius: radius * spot.scale, colors[i % 2], strength: 0.20)
        }
    }

    private func cloud(_ ctx: GraphicsContext, _ spot: SkyLens.Spot, radius: Double, _ color: Color, strength: Double) {
        glow(ctx, spot, radius: radius, [(color.opacity(strength), 0), (color.opacity(strength * 0.55), 0.35),
                                         (color.opacity(strength * 0.15), 0.7), (color.opacity(0), 1)])
    }

    private func paintConstellations(in ctx: GraphicsContext) {
        for (index, group) in map.constellations.enumerated() {
            let spots = group.points.map(lens.spot)
            guard spots.contains(where: { $0.map { lens.shows($0, radius: 1) } ?? false }) else { continue }
            var path = Path()
            for (a, b) in zip(spots, spots.dropFirst()) {
                guard let a, let b else { continue }
                path.move(to: CGPoint(x: a.x, y: a.y))
                path.addLine(to: CGPoint(x: b.x, y: b.y))
            }
            let chosen = selection == .constellation(index)
            ctx.stroke(path, with: .color(theme.star.opacity(chosen ? 0.85 : 0.38)),
                       style: StrokeStyle(lineWidth: chosen ? 2 : 1.2, lineCap: .round))
        }
    }

    /// Hollow rings where the coming stars go; the next one is bright.
    private func paintUpcoming(in ctx: GraphicsContext) {
        for (index, point) in map.upcoming.enumerated() {
            guard let spot = lens.spot(point), lens.shows(spot, radius: 0.2) else { continue }
            let isNext = index == 0
            let pulse: Double = isNext ? wave(speed: 2.4, phase: 0, swing: 0.12) : 1
            let smallest: Double = isNext ? 5 : 3
            let r: Double = max(smallest, 0.09 * spot.scale) * pulse
            ctx.stroke(circle(spot, r), with: .color(theme.star.opacity(isNext ? 0.9 : 0.28)), lineWidth: isNext ? 1.8 : 1.1)
        }
    }

    private static let blueStar = Color(red: 0.75, green: 0.86, blue: 1)
    private static let goldStar = Color(red: 1, green: 0.88, blue: 0.70)

    /// A star: a small bright disc in a soft halo. Most take the chosen sky's star colour.
    private func paintStar(_ day: DayKey, in ctx: GraphicsContext) {
        guard let point = map.position(of: day), let spot = lens.spot(point), lens.shows(spot, radius: 0.4) else { return }
        var rng = Self.rng(day, 2)
        let tints: [Color] = [theme.star, theme.star, Self.blueStar, Self.goldStar]
        let tint = tints[rng.int(below: tints.count)]
        let phase: Double = rng.unit() * 2 * Double.pi
        let twinkle = wave(speed: 1.7, phase: phase, swing: 0.12)
        let r: Double = min(max(0.05 * spot.scale, 1.8), 8)
        glow(ctx, spot, radius: r * 4.5, [(tint.opacity(0.6 * twinkle), 0), (tint.opacity(0.28 * twinkle), 0.2),
                                          (tint.opacity(0.07), 0.5), (tint.opacity(0), 1)])
        ctx.fill(circle(spot, r), with: .color(.white))
    }

    /// A Supernova: a white-hot core, a golden blaze, uneven rays and the shell it threw off.
    private func paintSupernova(_ day: DayKey, in ctx: GraphicsContext) {
        guard let point = map.position(of: day), let spot = lens.spot(point), lens.shows(spot, radius: 1.1) else { return }
        var rng = Self.rng(day, 3)
        let phase: Double = rng.unit() * 2 * Double.pi
        let size: Double = max(spot.scale, 22) * wave(speed: 1.3, phase: phase, swing: 0.03)
        let blaze = Color(red: 1, green: 0.62, blue: 0.25), hot = Color(red: 1, green: 0.96, blue: 0.85)
        glow(ctx, spot, radius: 0.9 * size, [(blaze.opacity(0.8), 0), (blaze.opacity(0.45), 0.15),
                                             (blaze.opacity(0.12), 0.5), (blaze.opacity(0), 1)])
        let center = CGPoint(x: spot.x, y: spot.y)
        var rays = Path()
        for i in 0..<14 {
            let turn: Double = (Double(i) + rng.unit() * 0.7) / 14
            let angle: Double = turn * 2 * Double.pi
            let length: Double = (0.4 + rng.unit() * 0.5) * size
            let tipX: Double = spot.x + cos(angle) * length, tipY: Double = spot.y + sin(angle) * length
            rays.move(to: center)
            rays.addLine(to: CGPoint(x: tipX, y: tipY))
        }
        ctx.stroke(rays, with: .radialGradient(Gradient(colors: [hot.opacity(0.6), hot.opacity(0)]), center: center,
                                               startRadius: 0, endRadius: 0.8 * size), lineWidth: 1)
        // The shell: bright at its rim, fading inward, so it reads as a bubble.
        let shell = 0.52 * size
        ctx.fill(circle(spot, shell), with: .radialGradient(
            Gradient(stops: [.init(color: blaze.opacity(0), location: 0.7), .init(color: blaze.opacity(0.30), location: 0.95),
                             .init(color: blaze.opacity(0.10), location: 1)]),
            center: center, startRadius: 0, endRadius: shell))
        glow(ctx, spot, radius: 0.2 * size, [(hot, 0), (hot.opacity(0.9), 0.5), (hot.opacity(0), 1)])
    }

    private func paintSelection(in ctx: GraphicsContext) {
        guard case .day(let day)? = selection, let point = map.position(of: day), let spot = lens.spot(point) else { return }
        ctx.stroke(circle(spot, max(16, 0.16 * spot.scale)), with: .color(.white.opacity(0.7)), lineWidth: 1.5)
    }

    // MARK: Meteors

    private struct Meteor {
        let start: SkyPoint
        let phase: Double, period: Double
    }

    /// Meteors fall side by side from all over the sky, so they seem to fan out from one spot.
    private static let meteors: [Meteor] = {
        var rng = SeededRandom(seed: 0x4D_45_54_45)  // "METE"
        return (0..<110).map { _ in
            let around: Double = rng.unit() * 2 * Double.pi
            let height: Double = rng.unit() * 1.5 - 0.6
            let flat: Double = max(1 - height * height, 0).squareRoot()
            let direction = SkyPoint(cos(around) * flat, height, sin(around) * flat)
            let distance: Double = 7 + rng.unit() * 4
            return Meteor(start: direction * distance, phase: rng.unit(), period: 5 + rng.unit() * 5)
        }
    }()
    private static let fall = SkyPoint(0.46, -0.80, 0.38)

    /// The week's shower: fewer meteors each day. Kept still, a few hang mid-fall.
    private func paintMeteors(in ctx: GraphicsContext) {
        guard map.meteorShower > 0 else { return }
        let count = Int((Double(Self.meteors.count) * map.meteorShower).rounded(.up))
        for (index, meteor) in Self.meteors.prefix(count).enumerated() {
            let progress: Double
            if let time {
                // Each falls for 0.9 s of its period.
                let turns: Double = time / meteor.period + meteor.phase
                progress = (turns - turns.rounded(.down)) * meteor.period / 0.9
            } else {
                guard index % 4 == 0 else { continue }
                progress = 0.3 + meteor.phase * 0.4
            }
            guard progress < 1 else { continue }
            let head = meteor.start + Self.fall * (progress * 4)
            guard let a = lens.spot(head - Self.fall * 1.3), let b = lens.spot(head), lens.shows(b, radius: 1.5) else { continue }
            var path = Path()
            let tail = CGPoint(x: a.x, y: a.y), tip = CGPoint(x: b.x, y: b.y)
            path.move(to: tail)
            path.addLine(to: tip)
            let light = sin(progress * .pi)
            ctx.stroke(path, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.9 * light)]),
                                                   startPoint: tail, endPoint: tip),
                       style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }

    // MARK: Brushes

    /// Breathes around 1 by `swing`; still, it's 1.
    private func wave(speed: Double, phase: Double, swing: Double) -> Double {
        guard let time else { return 1 }
        return 1 + swing * sin(time * speed + phase)
    }

    private func circle(_ spot: SkyLens.Spot, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: spot.x - r, y: spot.y - r, width: r * 2, height: r * 2))
    }

    private func glow(_ ctx: GraphicsContext, _ spot: SkyLens.Spot, radius: Double, _ stops: [(Color, Double)]) {
        ctx.fill(circle(spot, radius), with: .radialGradient(
            Gradient(stops: stops.map { Gradient.Stop(color: $0.0, location: $0.1) }),
            center: CGPoint(x: spot.x, y: spot.y), startRadius: 0, endRadius: radius))
    }
}
