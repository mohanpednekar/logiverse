import PuzzleCore
import SwiftUI

/// Lone numbers: a grid of numbers. Tap to shade a cell, again to circle it as kept, again to clear.
struct LoneNumbersBoard: View {
    let session: GameSession
    let conflicts: Set<Int>
    var hintCells: Set<Int> = []
    let tint: Color
    let onTap: (Int) -> Void

    private var n: Int { session.puzzle.size }
    private var numbers: [Int] { session.puzzle.layout ?? [] }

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
        let number = numbers.indices.contains(i) ? numbers[i] : 0
        let value = session.entries[i]
        let bad = conflicts.contains(i)
        ZStack {
            Rectangle().fill(value == 1 ? Color.black.opacity(0.8) : Color.white.opacity(0.08))
            Rectangle().strokeBorder(Theme.gridLine, lineWidth: 0.5)
            if value == 0 {
                Circle()
                    .strokeBorder(bad ? Theme.conflict : tint, lineWidth: 2)
                    .padding(size * 0.12)
            }
            Text("\(number)")
                .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
                .foregroundStyle(bad ? Theme.conflict : value == 1 ? .white.opacity(0.3) : .white)
            if bad && value == 1 { Rectangle().strokeBorder(Theme.conflict, lineWidth: 2) }
        }
        .animation(.easeOut(duration: 0.15), value: value)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(number), \(value == 1 ? "shaded" : value == 0 ? "kept" : "open")\(bad ? ", breaks a rule" : "")")
        .accessibilityIdentifier("lone-cell-\(i)")
        .accessibilityAction { onTap(i) }
    }
}
