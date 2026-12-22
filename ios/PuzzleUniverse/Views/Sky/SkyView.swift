import PuzzleCore
import SwiftUI

/// Where a player's sky goes so other players can see it. Today nothing is published: there is
/// no shared store yet (CloudKit's public database or Game Center would do). A real publisher
/// takes the `PublicSky` snapshot, which holds only days and rewards, nothing personal.
protocol SkyPublishing {
    func publish(_ sky: PublicSky) async
}

/// Keeps the sky on this device until a shared store exists.
struct LocalOnlySkyPublisher: SkyPublishing {
    func publish(_ sky: PublicSky) async {}
}

/// The player's sky: a star for every streak day, lines joining each constellation of seven,
/// a soft cloud for each Nebula and a bright burst for each Supernova. Stars sit where their
/// day puts them (`PublicSky.position(of:)`), so the sky looks the same to anyone viewing it.
/// Nothing here changes play.
struct SkyView: View {
    let sky: PublicSky
    /// Today, so a constellation finished today shows its meteor shower; it's gone by tomorrow.
    var today: DayKey? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Canvas { ctx, size in
                    func point(_ day: DayKey) -> CGPoint {
                        let p = PublicSky.position(of: day)
                        return CGPoint(x: p.x * size.width, y: p.y * size.height)
                    }
                    for day in sky.nebulae {
                        let c = point(day)
                        let r = size.width * 0.09
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                 with: .radialGradient(Gradient(colors: [Color.purple.opacity(0.45), .clear]),
                                                       center: c, startRadius: 0, endRadius: r))
                    }
                    for group in sky.constellations {
                        var path = Path()
                        for (i, day) in group.enumerated() {
                            if i == 0 { path.move(to: point(day)) } else { path.addLine(to: point(day)) }
                        }
                        ctx.stroke(path, with: .color(.white.opacity(0.35)), lineWidth: 1)
                    }
                    for day in sky.stars {
                        let c = point(day)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2.5, y: c.y - 2.5, width: 5, height: 5)), with: .color(.white))
                    }
                    for day in sky.supernovae {
                        let c = point(day)
                        let r = size.width * 0.05
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                 with: .radialGradient(Gradient(colors: [.yellow, .orange.opacity(0.5), .clear]),
                                                       center: c, startRadius: 0, endRadius: r))
                    }
                }
                .overlay {
                    if let today, sky.constellations.last?.last == today { MeteorShowerView() }
                }
                .aspectRatio(1, contentMode: .fit)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.panelStroke))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary)
                .accessibilityIdentifier("sky-canvas")

                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("Stars", value: "\(sky.stars.count)")
                    LabeledContent("Constellations", value: "\(sky.constellations.count)")
                    LabeledContent(DailyRewards.tierRewardPlural, value: "\(sky.nebulae.count)")
                    LabeledContent(DailyRewards.fullClearRewardPlural, value: "\(sky.supernovae.count)")
                }
                .font(.subheadline)
                .padding(14)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("Clear five dailies for a day's star; seven stars in a row join into a constellation. Clear 15 in a day for a \(DailyRewards.tierReward.lowercased()), all 25 for a \(DailyRewards.fullClearReward.lowercased()). Soon other players will be able to visit your sky.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        .background { StarfieldBackground() }
        .navigationTitle("Your sky")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summary: String {
        "Your sky: \(sky.stars.count) stars, \(sky.constellations.count) constellations, "
            + "\(sky.nebulae.count) \(DailyRewards.tierRewardPlural.lowercased()), "
            + "\(sky.supernovae.count) \(DailyRewards.fullClearRewardPlural.lowercased())"
    }
}

/// A meteor shower: bright streaks falling across the view for a few seconds, for the day a
/// week of streak stars joins into a constellation. Reduce Motion shows a still scatter.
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
