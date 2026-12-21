import PuzzleCore
import SwiftUI

struct TakuzuBoard: View {
    static let sunColor = Color(red: 1.0, green: 0.74, blue: 0.28)
    static let moonColor = Color(red: 0.55, green: 0.70, blue: 1.0)

    let session: GameSession
    let conflicts: Set<Int>
    /// Cells the current hint points at.
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var n: Int { session.puzzle.size }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let gap = side * 0.012
            let cell = (side - gap * CGFloat(n - 1)) / CGFloat(n)
            ZStack(alignment: .topLeading) {
                ForEach(0..<(n * n), id: \.self) { i in
                    cellView(i, size: cell)
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: cell * 0.2)
                        .offset(x: CGFloat(i % n) * (cell + gap), y: CGFloat(i / n) * (cell + gap))
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let col = min(n - 1, max(0, Int(value.location.x / (cell + gap))))
                    let row = min(n - 1, max(0, Int(value.location.y / (cell + gap))))
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let given = session.isGiven(i)
        let value = session.entries[i]
        let bad = conflicts.contains(i)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .fill(given ? Color.white.opacity(0.13) : Theme.boardBackground)
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .strokeBorder(bad ? Theme.conflict : Theme.gridLine, lineWidth: bad ? 2 : 1)
            if let value {
                Image(systemName: value == 1 ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: size * 0.5, weight: given ? .bold : .regular))
                    .foregroundStyle(value == 1 ? Self.sunColor : Self.moonColor)
                    .opacity(given ? 1 : 0.92)
                    .shadow(color: (value == 1 ? Self.sunColor : Self.moonColor).opacity(given ? 0 : 0.6), radius: size * 0.12)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: value)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(value == 1 ? "sun" : value == 0 ? "moon" : "empty")\(given ? ", given" : "")")
        .accessibilityAction { onTap(i) }
    }
}
