import PuzzleCore
import SwiftUI

/// Shape fit: an outline on a grid. Paint its cells with the chosen piece by tapping or
/// dragging; each piece's squares glow in its own colour.
struct ShapeFitBoard: View {
    let session: GameSession
    let conflicts: Set<Int>
    /// Cells the current hint points at.
    var hintCells: Set<Int> = []
    let onPaint: (Int, Bool) -> Void
    let onEnd: () -> Void

    @State private var lastCell: Int?
    /// Falls back to false when a drag ends or the system cancels it.
    @GestureState private var dragging = false

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }

    /// One colour per piece, the same in the board and the tray.
    static func color(for piece: Int) -> Color {
        let palette: [Color] = [
            Color(red: 0.42, green: 0.84, blue: 0.98), Color(red: 1.0, green: 0.55, blue: 0.45),
            Color(red: 0.62, green: 0.90, blue: 0.40), Color(red: 0.98, green: 0.80, blue: 0.32),
            Color(red: 0.78, green: 0.55, blue: 1.0), Color(red: 1.0, green: 0.50, blue: 0.75),
            Color(red: 0.40, green: 0.95, blue: 0.80),
        ]
        return palette[(max(piece, 1) - 1) % palette.count]
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: side, height: side)
                ForEach(0..<puzzle.cellCount, id: \.self) { i in
                    if !session.isGiven(i) {
                        cellView(i, size: cell)
                            .frame(width: cell, height: cell)
                            .hintGlow(hintCells.contains(i), cornerRadius: cell * 0.16)
                            .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
                    }
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragging) { _, state, _ in state = true }
                    .onChanged { value in
                        let col = Int(value.location.x / cell), row = Int(value.location.y / cell)
                        guard (0..<n).contains(col), (0..<n).contains(row) else { return }
                        let i = row * n + col
                        if lastCell == nil {
                            onPaint(i, true)
                        } else if lastCell != i {
                            onPaint(i, false)
                        }
                        lastCell = i
                    }
                    .onEnded { _ in
                        lastCell = nil
                        onEnd()
                    }
            )
            .onChange(of: dragging) { _, active in
                guard !active, lastCell != nil else { return }
                lastCell = nil
                onEnd()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let piece = session.entries[i]
        let bad = conflicts.contains(i)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .fill(piece.map { Self.color(for: $0).opacity(0.85) } ?? Theme.boardBackground)
                .padding(size * 0.03)
            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .strokeBorder(bad ? Theme.conflict : Theme.gridLine, lineWidth: bad ? 2.5 : 1)
                .padding(size * 0.03)
            if let piece {
                Text("\(piece)")
                    .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
                    .foregroundStyle(.black.opacity(0.45))
            }
        }
        .animation(.spring(response: 0.2, dampingFraction: 0.75), value: piece)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(piece.map { "piece \($0)" } ?? "empty")\(bad ? ", doesn't fit" : "")")
        .accessibilityIdentifier("shape-cell-\(i)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onPaint(i, true)
            onEnd()
        }
    }
}

/// The pieces to place, drawn in their colours. Tap one to place its squares next.
struct PieceTray: View {
    let pieces: [[GridPoint]]
    let selected: Int
    let placed: Set<Int>
    let onChoose: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { index, squares in
                    let piece = index + 1
                    Button { onChoose(piece) } label: {
                        VStack(spacing: 6) {
                            PieceShape(squares: squares, color: ShapeFitBoard.color(for: piece))
                                .frame(width: 54, height: 54)
                            Image(systemName: placed.contains(index) ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(placed.contains(index) ? Theme.lineDone : .white.opacity(0.35))
                        }
                        .padding(8)
                        .background(piece == selected ? ShapeFitBoard.color(for: piece).opacity(0.25) : Theme.panel,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(piece == selected ? ShapeFitBoard.color(for: piece) : Theme.panelStroke,
                                          lineWidth: piece == selected ? 2 : 1))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Piece \(piece), \(squares.count) squares\(placed.contains(index) ? ", placed" : "")")
                    .accessibilityIdentifier("shape-piece-\(piece)")
                    .accessibilityAddTraits(piece == selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

/// A piece's squares, scaled to fit.
struct PieceShape: View {
    let squares: [GridPoint]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let rows = (squares.map(\.row).max() ?? 0) + 1
            let cols = (squares.map(\.column).max() ?? 0) + 1
            let unit = min(geo.size.width / CGFloat(cols), geo.size.height / CGFloat(rows))
            let dx = (geo.size.width - unit * CGFloat(cols)) / 2
            let dy = (geo.size.height - unit * CGFloat(rows)) / 2
            ForEach(squares, id: \.self) { square in
                RoundedRectangle(cornerRadius: unit * 0.2, style: .continuous)
                    .fill(color)
                    .frame(width: unit * 0.9, height: unit * 0.9)
                    .position(x: dx + (CGFloat(square.column) + 0.5) * unit, y: dy + (CGFloat(square.row) + 0.5) * unit)
            }
        }
        .accessibilityHidden(true)
    }
}
