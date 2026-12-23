import PuzzleCore
import SwiftUI

/// A meteor shower: bright streaks falling across the completion screen for a few seconds,
/// when a week of streak stars joins into a constellation. (The sky draws its own: `SkyPainter`.) Reduce Motion shows a still scatter.
struct MeteorShowerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private struct Meteor {
        let x: Double, delay: Double, length: Double
    }

    private static let meteors: [Meteor] = {
        var rng = SeededRandom(seed: 7)
        return (0..<14).map { _ in Meteor(x: rng.unit() * 1.2, delay: rng.unit() * 2.2, length: 0.08 + rng.unit() * 0.1) }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0.6 : context.date.timeIntervalSince(start)
            Canvas { ctx, size in
                for meteor in Self.meteors {
                    // Each meteor crosses in 0.9 s after its delay; the shower is over by 3.5 s.
                    let p = (t - meteor.delay) / 0.9
                    guard reduceMotion || (0...1).contains(p) else { continue }
                    let progress = reduceMotion ? meteor.delay / 2.2 : p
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
