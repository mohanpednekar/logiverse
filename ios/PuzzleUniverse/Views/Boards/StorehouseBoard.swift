import PuzzleCore
import SwiftUI

/// Storehouse sowing: two rows of pits with the storehouse at the right end. The player sows
/// from the bottom row; seeds travel right along it, into the storehouse, then left along the
/// top row.
struct StorehouseBoard: View {
    let session: GameSession
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }
    /// Pits per row.
    private var k: Int { n - 1 }
    private var store: Int { n + k }

    var body: some View {
        GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(k + 1), geo.size.height / 2.4)
            let width = cell * CGFloat(k + 1)
            VStack(spacing: cell * 0.15) {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        row((0..<k).map { $0 }, size: cell, own: false)
                        row((0..<k).map { n + $0 }, size: cell, own: true)
                    }
                    storehouse(size: cell)
                        .frame(width: cell, height: cell * 2)
                        .hintGlow(hintCells.contains(store), cornerRadius: cell * 0.3)
                }
                .frame(width: width)
                directions
                    .frame(width: width, height: cell * 0.25)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGFloat(k + 1) / 2.4, contentMode: .fit)
    }

    private func row(_ cells: [Int], size: CGFloat, own: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(cells, id: \.self) { i in
                pit(i, size: size, own: own)
                    .frame(width: size, height: size)
                    .hintGlow(hintCells.contains(i), cornerRadius: size * 0.5)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(i) }
            }
        }
    }

    /// Arrows under the board: right along your row, left along the top.
    private var directions: some View {
        HStack {
            Image(systemName: "arrow.right")
            Text("your row, then the storehouse, then back along the top")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Image(systemName: "arrow.uturn.left")
        }
        .font(.caption2)
        .foregroundStyle(puzzle.kind.color.opacity(0.7))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func pit(_ i: Int, size: CGFloat, own: Bool) -> some View {
        let seeds = session.entries[i] ?? 0
        ZStack {
            Circle()
                .fill(own ? puzzle.kind.color.opacity(0.14) : Theme.boardBackground)
                .padding(size * 0.08)
            Circle()
                .strokeBorder(own ? puzzle.kind.color.opacity(0.8) : Theme.gridLine, lineWidth: own ? 2 : 1)
                .padding(size * 0.08)
            Text("\(seeds)")
                .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                .foregroundStyle(seeds == 0 ? .white.opacity(0.25) : Theme.given)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: seeds)
        .accessibilityElement()
        .accessibilityLabel("\(own ? "Your" : "Top") pit \(i % n + 1), \(seeds) seed\(seeds == 1 ? "" : "s")")
        .accessibilityIdentifier("storehouse-pit-\(i)")
        .accessibilityAddTraits(own ? .isButton : [])
        .accessibilityAction { onTap(i) }
    }

    @ViewBuilder
    private func storehouse(size: CGFloat) -> some View {
        let seeds = session.entries[store] ?? 0
        let total = puzzle.solution[store]
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.4, style: .continuous)
                .fill(puzzle.kind.color.opacity(0.22))
                .padding(size * 0.08)
            RoundedRectangle(cornerRadius: size * 0.4, style: .continuous)
                .strokeBorder(puzzle.kind.color, lineWidth: 2)
                .padding(size * 0.08)
            VStack(spacing: 2) {
                Text("Store")
                    .font(.system(size: size * 0.18, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("\(seeds)/\(total)")
                    .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.given)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: seeds)
        .accessibilityElement()
        .accessibilityLabel("Storehouse, \(seeds) of \(total) seeds")
        .accessibilityIdentifier("storehouse-store")
    }
}
