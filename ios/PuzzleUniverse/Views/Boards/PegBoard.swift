import PuzzleCore
import SwiftUI

/// Peg solitaire: holes in a cross or a cut square, pegs as little spheres. Tap a peg, then the
/// hole to jump into. The finishing hole wears a ring.
struct PegBoard: View {
    let session: GameSession
    let selected: Int?
    /// Holes the current hint points at.
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }

    var body: some View {
        let targets = Set(session.legalMoves.filter { $0.from == selected }.map(\.to))
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: side, height: side)
                ForEach(0..<puzzle.cellCount, id: \.self) { i in
                    if !session.isGiven(i) {
                        hole(i, size: cell, isTarget: targets.contains(i))
                            .frame(width: cell, height: cell)
                            .hintGlow(hintCells.contains(i), cornerRadius: cell * 0.5)
                            .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
                    }
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let col = Int(value.location.x / cell), row = Int(value.location.y / cell)
                    guard (0..<n).contains(col), (0..<n).contains(row) else { return }
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func hole(_ i: Int, size: CGFloat, isTarget: Bool) -> some View {
        let peg = session.entries[i] == 1
        let finish = puzzle.solution[i] == 1
        ZStack {
            Circle()
                .fill(Theme.boardBackground)
                .padding(size * 0.14)
            Circle()
                .strokeBorder(Theme.gridLine, lineWidth: 1)
                .padding(size * 0.14)
            if finish {
                Circle()
                    .strokeBorder(puzzle.kind.color, style: StrokeStyle(lineWidth: max(2, size * 0.06), dash: [size * 0.1, size * 0.07]))
                    .padding(size * 0.06)
            }
            if isTarget {
                Circle()
                    .fill(puzzle.kind.color.opacity(0.35))
                    .padding(size * 0.3)
            }
            if peg {
                Circle()
                    .fill(RadialGradient(colors: [puzzle.kind.secondaryColor, puzzle.kind.color, puzzle.kind.color.opacity(0.7)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.4))
                    .shadow(color: puzzle.kind.color.opacity(i == selected ? 0.9 : 0.3), radius: i == selected ? size * 0.18 : size * 0.06)
                    .padding(size * 0.2)
                    .overlay {
                        if i == selected {
                            Circle().strokeBorder(Color.white, lineWidth: 2).padding(size * 0.16)
                        }
                    }
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: peg)
        .accessibilityElement()
        .accessibilityLabel(label(i, peg: peg, finish: finish, isTarget: isTarget))
        .accessibilityIdentifier("peg-hole-\(i)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(i == selected ? .isSelected : [])
        .accessibilityAction { onTap(i) }
    }

    private func label(_ i: Int, peg: Bool, finish: Bool, isTarget: Bool) -> String {
        var parts = ["Row \(i / n + 1), column \(i % n + 1)", peg ? "peg" : "empty hole"]
        if finish { parts.append("finishing hole") }
        if isTarget { parts.append("the chosen peg can jump here") }
        return parts.joined(separator: ", ")
    }
}
