import PuzzleCore
import SwiftUI

struct SlidingTilesBoard: View {
    let session: GameSession
    let hintCells: Set<Int>
    let onTap: (Int) -> Void
    var body: some View {
        let legal = Set(session.legalMoves.map(\.from))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(session.entries.indices, id: \.self) { cell in
                let value = session.entries[cell] ?? 0
                Button { onTap(cell) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(value == 0 ? Color.black.opacity(0.5) : session.puzzle.kind.color.opacity(legal.contains(cell) ? 0.40 : 0.18))
                        RoundedRectangle(cornerRadius: 14).strokeBorder(hintCells.contains(cell) ? Color.yellow : Color.white.opacity(legal.contains(cell) ? 0.8 : 0.2), lineWidth: hintCells.contains(cell) ? 3 : 1)
                        if value != 0 { Text("\(value)").font(.largeTitle.bold().monospacedDigit()).foregroundStyle(.white) }
                    }.aspectRatio(1, contentMode: .fit)
                }
                .buttonStyle(.plain)
                .disabled(!legal.contains(cell))
                .accessibilityLabel(value == 0 ? "Blank, row \(cell / 3 + 1), column \(cell % 3 + 1)" : "Tile \(value), row \(cell / 3 + 1), column \(cell % 3 + 1)")
                .accessibilityIdentifier("sliding-tile-\(cell)")
            }
        }
        .padding(8)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 20))
    }
}
