import PuzzleCore
import SwiftUI

/// Light up: white cells and dark walls (some numbered). Tap a white cell for a bulb, again for
/// a cross, again to clear. Lit cells glow so the player can see what is still dark.
struct LightUpBoard: View {
    static let bulbColor = Color(red: 1.0, green: 0.86, blue: 0.36)

    let session: GameSession
    let conflicts: Set<Int>
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var n: Int { session.puzzle.size }
    private var layout: [Int] { session.puzzle.layout ?? [] }

    var body: some View {
        let lit = Rules.litCells(in: session.puzzle, entries: session.entries)
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                ForEach(0..<(n * n), id: \.self) { i in
                    square(i, size: cell, lit: lit.contains(i))
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: 2)
                        .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
                }
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Theme.gridLineBold, lineWidth: 1.5)
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let col = min(n - 1, max(0, Int(value.location.x / cell)))
                    let row = min(n - 1, max(0, Int(value.location.y / cell)))
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func square(_ i: Int, size: CGFloat, lit: Bool) -> some View {
        let code = layout.indices.contains(i) ? layout[i] : -1
        let value = session.entries[i]
        let bad = conflicts.contains(i)
        ZStack {
            if code == -1 {
                Rectangle().fill(lit ? Self.bulbColor.opacity(0.22) : Color.white.opacity(0.08))
                Rectangle().strokeBorder(Theme.gridLine, lineWidth: 0.5)
                if bad { Rectangle().strokeBorder(Theme.conflict, lineWidth: 2) }
                if value == 1 {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: size * 0.5))
                        .foregroundStyle(bad ? Theme.conflict : Self.bulbColor)
                        .shadow(color: Self.bulbColor.opacity(0.7), radius: size * 0.15)
                        .transition(.scale.combined(with: .opacity))
                } else if value == 0 {
                    Image(systemName: "xmark")
                        .font(.system(size: size * 0.28, weight: .medium))
                        .foregroundStyle(.white.opacity(0.35))
                }
            } else {
                Rectangle().fill(Color.black.opacity(0.75))
                if code >= 0 {
                    Text("\(code)")
                        .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
                        .foregroundStyle(bad ? Theme.conflict : .white)
                }
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: value)
        .accessibilityElement()
        .accessibilityLabel(label(i, code: code, value: value, lit: lit, bad: bad))
        .accessibilityIdentifier("lightup-cell-\(i)")
        .accessibilityAction { onTap(i) }
    }

    private func label(_ i: Int, code: Int, value: Int?, lit: Bool, bad: Bool) -> String {
        let place = "Row \(i / n + 1), column \(i % n + 1)"
        if code == -2 { return "\(place), wall" }
        if code >= 0 { return "\(place), wall numbered \(code)\(bad ? ", wrong number of bulbs" : "")" }
        let what = value == 1 ? "bulb" : value == 0 ? "crossed out" : "empty"
        return "\(place), \(what), \(lit ? "lit" : "dark")\(bad ? ", shines on another bulb" : "")"
    }
}
