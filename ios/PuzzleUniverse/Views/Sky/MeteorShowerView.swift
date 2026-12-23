import PuzzleCore
import SwiftUI

/// A meteor shower: bright streaks falling across the completion screen for a few seconds,
/// when a week of streak stars joins into a constellation. (The sky draws its own: `SkyPainter`.) Reduce Motion shows a still scatter.
struct MeteorShowerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0.6 : context.date.timeIntervalSince(start)
            Canvas { ctx, size in
                for meteor in MeteorShower.meteors {
                    // The haptic ticks as each one crosses the middle, so both read `MeteorShower`.
                    let p = (t - meteor.delay) / MeteorShower.crossing
                    guard reduceMotion || (0...1).contains(p) else { continue }
                    let progress = reduceMotion ? meteor.delay / MeteorShower.spread : p
                    let head = CGPoint(x: (meteor.x - progress * 0.5) * size.width, y: progress * size.height)
                    let tail = CGPoint(x: head.x + meteor.length * size.width * 0.5, y: head.y - meteor.length * size.height)
                    var path = Path()
                    path.move(to: tail)
                    path.addLine(to: head)
                    ctx.stroke(path, with: .linearGradient(Gradient(colors: [.clear, .white]), startPoint: tail, endPoint: head),
                               style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
