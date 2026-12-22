import PuzzleCore
import SwiftUI

/// Sowing: pits run clockwise around the edge of the board, starting from the store in the
/// top-left corner. Tap a pit to sow its seeds.
struct SowingBoard: View {
    let session: GameSession
    /// Pits the current hint points at.
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }
    private var ring: [Int] { (0..<puzzle.cellCount).filter { !session.isGiven($0) } }
    private var store: Int { 0 }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: side, height: side)
                // The middle of the ring shows which way seeds travel.
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: cell * CGFloat(n - 2) * 0.5, weight: .light))
                    .foregroundStyle(puzzle.kind.color.opacity(0.25))
                    .position(x: side / 2, y: side / 2)
                    .accessibilityHidden(true)
                ForEach(ring, id: \.self) { i in
                    pit(i, size: cell)
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: cell * 0.3)
                        .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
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
    private func pit(_ i: Int, size: CGFloat) -> some View {
        let seeds = session.entries[i] ?? 0
        let isStore = i == store
        let total = puzzle.solution[store]
        ZStack {
            RoundedRectangle(cornerRadius: size * (isStore ? 0.22 : 0.5), style: .continuous)
                .fill(isStore ? puzzle.kind.color.opacity(0.22) : Theme.boardBackground)
                .padding(size * 0.06)
            RoundedRectangle(cornerRadius: size * (isStore ? 0.22 : 0.5), style: .continuous)
                .strokeBorder(isStore ? puzzle.kind.color : Theme.gridLine, lineWidth: isStore ? 2 : 1)
                .padding(size * 0.06)
            if !isStore && seeds > 0 && seeds <= 6 {
                SeedDots(count: seeds, color: puzzle.kind.secondaryColor.opacity(0.35))
                    .padding(size * 0.2)
            }
            VStack(spacing: 0) {
                if isStore {
                    Text("Store")
                        .font(.system(size: size * 0.16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Text(isStore ? "\(seeds)/\(total)" : "\(seeds)")
                    .font(.system(size: size * (isStore ? 0.26 : 0.4), weight: .bold, design: .rounded))
                    .foregroundStyle(seeds == 0 && !isStore ? .white.opacity(0.25) : Theme.given)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: seeds)
        .accessibilityElement()
        .accessibilityLabel(isStore ? "Store, \(seeds) of \(total) seeds" : "Pit, \(seeds) seed\(seeds == 1 ? "" : "s")")
        .accessibilityIdentifier(isStore ? "sowing-store" : "sowing-pit-\(i)")
        .accessibilityAddTraits(isStore ? [] : .isButton)
        .accessibilityAction { onTap(i) }
    }
}

/// A few seeds drawn as dots, for small counts.
private struct SeedDots: View {
    let count: Int
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) * 0.14
            ForEach(0..<count, id: \.self) { k in
                let angle = Double(k) / Double(max(count, 1)) * 2 * .pi
                Circle()
                    .fill(color)
                    .frame(width: r * 2, height: r * 2)
                    .position(x: geo.size.width / 2 + cos(angle) * geo.size.width * 0.32,
                              y: geo.size.height / 2 + sin(angle) * geo.size.height * 0.32)
            }
        }
        .accessibilityHidden(true)
    }
}
