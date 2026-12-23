import PuzzleCore
import SwiftUI

/// The body in the sky that stands for a level: a moon for Lunar, a sun for Solar, a blue-white
/// star for Stellar, a spiral galaxy for Galactic, and the wider cosmos, many galaxies in one
/// view, for Cosmic. Each has its own outline as well as its own colours, and all are smooth
/// emblems, so none is mistaken for a reward in the player's sky.
///
/// It fills a square `size` wide and is decorative: whatever shows it says the level in words.
struct LevelBody: View {
    let level: Difficulty
    let size: CGFloat
    /// How strongly it shines, 0...1.
    var glow: Double = 0.5

    var body: some View {
        Canvas { context, canvas in
            var ctx = context
            // Every body is drawn in a circle of radius 1.
            let unit: CGFloat = min(canvas.width, canvas.height) / 2
            ctx.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            ctx.scaleBy(x: unit, y: unit)
            let brush = LevelBrush(ctx: ctx, halo: 0.55 + 0.75 * min(max(glow, 0), 1))
            switch level {
            case .beginner: brush.moon()
            case .easy: brush.sun()
            case .medium: brush.star()
            case .hard: brush.galaxy()
            case .expert: brush.cosmos()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct LevelBrush {
    let ctx: GraphicsContext
    /// Multiplies the soft light around the body.
    let halo: Double

    // MARK: Lunar

    func moon() {
        let light = tone(0.75, 0.80, 1.0)
        disc(0, 0, 1, [(light.opacity(0.36 * halo), 0), (light.opacity(0.26 * halo), 0.7), (light.opacity(0), 1)])
        dot(0, 0, 0.78, tone(0.30, 0.33, 0.50))
        var face = ctx
        face.clip(to: circle(0, 0, 0.78))
        // The lit side: the moon less a disc of shadow, up and to the right.
        var lit = circle(0, 0, 0.78)
        lit.addPath(circle(0.44, -0.20, 0.68))
        face.fill(lit, with: .radialGradient(Gradient(colors: [.white, tone(0.76, 0.79, 0.92)]),
                                             center: CGPoint(x: -0.45, y: 0.25), startRadius: 0, endRadius: 1),
                  style: FillStyle(eoFill: true))
        let craters: [(Double, Double, Double)] = [(-0.52, -0.12, 0.11), (-0.40, 0.36, 0.15), (-0.08, 0.60, 0.09), (-0.62, 0.22, 0.06)]
        for (x, y, r) in craters { face.fill(circle(x, y, r), with: .color(tone(0.62, 0.65, 0.82).opacity(0.75))) }
        let shaded: [(Double, Double, Double)] = [(0.25, -0.30, 0.13), (0.45, 0.12, 0.08), (0.05, -0.02, 0.07)]
        for (x, y, r) in shaded { face.fill(circle(x, y, r), with: .color(tone(0.22, 0.25, 0.40).opacity(0.7))) }
    }

    // MARK: Solar

    func sun() {
        let blaze = tone(1.0, 0.70, 0.30)
        disc(0, 0, 1, [(blaze.opacity(0.55 * halo), 0), (blaze.opacity(0.38 * halo), 0.6), (blaze.opacity(0), 1)])
        var rays = Path()
        for i in 0..<12 {
            let angle: Double = Double(i) * Double.pi / 6
            let reach: Double = i % 2 == 0 ? 1 : 0.86
            rays.move(to: polar(angle - 0.13, 0.6))
            rays.addLine(to: polar(angle, reach))
            rays.addLine(to: polar(angle + 0.13, 0.6))
            rays.closeSubpath()
        }
        ctx.fill(rays, with: .color(tone(1.0, 0.78, 0.32)))
        disc(0, 0, 0.62, [(tone(1.0, 0.97, 0.78), 0), (tone(1.0, 0.85, 0.42), 0.55), (tone(1.0, 0.62, 0.22), 1)],
             from: CGPoint(x: -0.15, y: -0.18), reach: 0.85)
    }

    // MARK: Stellar

    /// Small, white-hot and blue at the rim, with four long spikes of light: nothing like the sun.
    func star() {
        let blue = tone(0.55, 0.75, 1.0)
        disc(0, 0, 1, [(blue.opacity(0.7 * halo), 0), (blue.opacity(0.32 * halo), 0.45), (blue.opacity(0), 1)])
        for i in 0..<4 {
            spike(Double.pi / 4 + Double(i) * Double.pi / 2, reach: 0.68, width: 0.10, tone(0.70, 0.85, 1.0).opacity(0.8))
        }
        for i in 0..<4 {
            spike(Double(i) * Double.pi / 2, reach: 1, width: 0.13, tone(0.88, 0.95, 1.0))
        }
        disc(0, 0, 0.44, [(.white, 0), (tone(0.86, 0.94, 1.0), 0.5), (tone(0.38, 0.62, 1.0), 1)],
             from: CGPoint(x: -0.08, y: -0.10), reach: 0.55)
    }

    private func spike(_ angle: Double, reach: Double, width: Double, _ color: Color) {
        var path = Path()
        path.move(to: polar(angle, reach))
        path.addLine(to: polar(angle + Double.pi / 2, width))
        path.addLine(to: polar(angle - Double.pi / 2, width))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    // MARK: Galactic

    /// One galaxy seen at a slant: two broad teal arms around a warm middle.
    func galaxy() {
        var tilted = self.ctx
        tilted.rotate(by: .radians(-0.42))
        tilted.scaleBy(x: 1, y: 0.70)
        let flat = LevelBrush(ctx: tilted, halo: halo)
        let mist = tone(0.20, 0.65, 0.75)
        flat.disc(0, 0, 1, [(tone(0.30, 0.90, 0.85).opacity(0.5 * halo), 0), (mist.opacity(0.3 * halo), 0.6), (mist.opacity(0), 1)])
        for start in [0, Double.pi] {
            tilted.fill(arm(from: start), with: .radialGradient(
                Gradient(stops: [.init(color: tone(1.0, 0.95, 0.80), location: 0), .init(color: tone(0.55, 0.95, 0.88), location: 0.35),
                                 .init(color: tone(0.16, 0.62, 0.78), location: 1)]),
                center: .zero, startRadius: 0, endRadius: 1))
        }
        let warm = tone(1.0, 0.92, 0.70)
        flat.disc(0, 0, 0.34, [(tone(1.0, 0.98, 0.90), 0), (warm.opacity(0.95), 0.45), (warm.opacity(0), 1)])
        let field: [(Double, Double, Double)] = [(-0.70, -0.50, 0.035), (0.62, 0.62, 0.04), (0.20, -0.78, 0.03), (-0.35, 0.75, 0.03)]
        for (x, y, r) in field { dot(x, y, r, .white.opacity(0.9)) }
    }

    /// An arm that winds outward, widest partway along and fine at its tip.
    private func arm(from start: Double) -> Path {
        var outer: [CGPoint] = [], inner: [CGPoint] = []
        for i in 0...40 {
            let t: Double = Double(i) / 40
            let r: Double = 0.14 + 0.76 * t
            let angle: Double = start + 3.7 * pow(t, 0.8)
            let half: Double = 0.125 * sin(Double.pi * min(1, 0.12 + t * 0.88)) + 0.006
            outer.append(polar(angle, r + half))
            inner.append(polar(angle, r - half))
        }
        var path = Path()
        path.addLines(outer + inner.reversed())
        path.closeSubpath()
        return path
    }

    // MARK: Cosmic

    private struct Island {
        let x: Double, y: Double, size: Double, turn: Double, squash: Double
        let color: Color
    }

    /// Everything at once: a round window full of far galaxies, no two alike.
    func cosmos() {
        let rim = tone(0.80, 0.35, 0.90)
        disc(0, 0, 1, [(rim.opacity(0.5 * halo), 0), (rim.opacity(0.4 * halo), 0.75), (rim.opacity(0), 1)])
        disc(0, 0, 0.84, [(tone(0.30, 0.12, 0.46), 0), (tone(0.13, 0.06, 0.30), 0.6), (tone(0.05, 0.03, 0.14), 1)],
             from: CGPoint(x: -0.20, y: -0.25), reach: 1.15)
        let islands = [
            Island(x: -0.40, y: -0.40, size: 0.30, turn: 0.5, squash: 0.5, color: tone(1.0, 0.62, 0.75)),
            Island(x: 0.32, y: -0.46, size: 0.24, turn: -0.6, squash: 0.55, color: tone(0.55, 0.85, 1.0)),
            Island(x: 0.46, y: 0.14, size: 0.28, turn: 1.2, squash: 0.5, color: tone(1.0, 0.82, 0.50)),
            Island(x: -0.06, y: 0.02, size: 0.36, turn: -0.35, squash: 0.55, color: tone(0.85, 0.60, 1.0)),
            Island(x: -0.52, y: 0.26, size: 0.22, turn: 0.2, squash: 0.8, color: tone(0.50, 0.95, 0.85)),
            Island(x: 0.10, y: 0.54, size: 0.27, turn: -0.2, squash: 0.45, color: tone(1.0, 0.60, 0.90)),
        ]
        for island in islands {
            var place = ctx
            place.translateBy(x: island.x, y: island.y)
            place.rotate(by: .radians(island.turn))
            place.scaleBy(x: island.size, y: island.size * island.squash)
            LevelBrush(ctx: place, halo: halo).disc(0, 0, 1, [(.white, 0), (island.color.opacity(0.95), 0.22),
                                                             (island.color.opacity(0.5), 0.6), (island.color.opacity(0), 1)])
        }
        let far: [(Double, Double, Double)] = [(-0.02, -0.62, 0.03), (0.14, -0.22, 0.022), (0.62, -0.22, 0.026), (-0.30, 0.60, 0.028),
                                               (-0.70, -0.08, 0.022), (0.40, 0.46, 0.022), (-0.22, 0.30, 0.02)]
        for (x, y, r) in far { dot(x, y, r, .white.opacity(0.85)) }
        ctx.stroke(circle(0, 0, 0.84), with: .linearGradient(
            Gradient(colors: [tone(1.0, 0.65, 0.90), tone(0.70, 0.50, 1.0), tone(0.45, 0.80, 1.0)]),
            startPoint: CGPoint(x: -0.6, y: -0.6), endPoint: CGPoint(x: 0.6, y: 0.6)), lineWidth: 0.06)
    }

    // MARK: Strokes

    private func tone(_ red: Double, _ green: Double, _ blue: Double) -> Color { Color(red: red, green: green, blue: blue) }

    private func polar(_ angle: Double, _ r: Double) -> CGPoint { CGPoint(x: cos(angle) * r, y: sin(angle) * r) }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func dot(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        ctx.fill(circle(x, y, r), with: .color(color))
    }

    /// A disc shaded from its middle, or from `light` out to `reach`.
    private func disc(_ x: Double, _ y: Double, _ r: Double, _ stops: [(Color, Double)], from light: CGPoint? = nil, reach: Double? = nil) {
        ctx.fill(circle(x, y, r), with: .radialGradient(
            Gradient(stops: stops.map { Gradient.Stop(color: $0.0, location: $0.1) }),
            center: light ?? CGPoint(x: x, y: y), startRadius: 0, endRadius: reach ?? r))
    }
}
