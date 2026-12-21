import PuzzleCore
import SwiftUI

/// Eight queens: a chequered board. Tap a square for a queen, again for a cross, again to clear.
struct QueensBoard: View {
    static let queenColor = Color(red: 0.98, green: 0.80, blue: 0.40)

    let session: GameSession
    let conflicts: Set<Int>
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var n: Int { session.puzzle.size }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                ForEach(0..<(n * n), id: \.self) { i in
                    square(i, size: cell)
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
    private func square(_ i: Int, size: CGFloat) -> some View {
        let given = session.isGiven(i)
        let value = session.entries[i]
        let bad = conflicts.contains(i)
        let dark = (i / n + i % n) % 2 == 1
        ZStack {
            Rectangle()
                .fill(dark ? Theme.boardBackground : Color.white.opacity(0.10))
            if bad {
                Rectangle().strokeBorder(Theme.conflict, lineWidth: 2)
            }
            if value == 1 {
                Image(systemName: "crown.fill")
                    .font(.system(size: size * 0.5, weight: given ? .bold : .regular))
                    .foregroundStyle(bad ? Theme.conflict : Self.queenColor)
                    .opacity(given ? 1 : 0.92)
                    .shadow(color: Self.queenColor.opacity(given ? 0 : 0.6), radius: size * 0.12)
                    .transition(.scale.combined(with: .opacity))
            } else if value == 0 {
                Image(systemName: "xmark")
                    .font(.system(size: size * 0.3, weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: value)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(value == 1 ? "queen" : value == 0 ? "crossed out" : "empty")\(given ? ", given" : "")\(bad ? ", under attack" : "")")
        .accessibilityIdentifier("queens-square-\(i)")
        .accessibilityAction { onTap(i) }
    }
}
