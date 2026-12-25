import PuzzleCore
import SwiftUI

struct NonogramBoard: View {
    let session: GameSession
    let conflicts: Set<Int>
    let selected: Int?
    /// Cells the current hint points at.
    var hintCells: Set<Int> = []
    let onPaint: (Int, Bool) -> Void
    let onEnd: () -> Void

    @State private var lastCell: Int?
    /// Falls back to false when a drag ends or the system cancels it.
    @GestureState private var dragging = false

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }
    private var rowClueSlots: Int { max(1, puzzle.rowClues.map(\.count).max() ?? 1) }
    private var colClueSlots: Int { max(1, puzzle.columnClues.map(\.count).max() ?? 1) }
    private let clueRatio: CGFloat = 0.62

    var body: some View {
        GeometryReader { geo in
            let cell = min(
                geo.size.width / (CGFloat(n) + clueRatio * CGFloat(rowClueSlots)),
                geo.size.height / (CGFloat(n) + clueRatio * CGFloat(colClueSlots))
            )
            let clueW = cell * clueRatio * CGFloat(rowClueSlots)
            let clueH = cell * clueRatio * CGFloat(colClueSlots)
            let grid = cell * CGFloat(n)

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: clueW, height: clueH)
                    columnClues(cell: cell, height: clueH)
                }
                HStack(spacing: 0) {
                    rowClues(cell: cell, width: clueW)
                    gridView(cell: cell)
                        .frame(width: grid, height: grid)
                }
            }
            .frame(width: clueW + grid, height: clueH + grid)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(
            (CGFloat(n) + clueRatio * CGFloat(rowClueSlots)) / (CGFloat(n) + clueRatio * CGFloat(colClueSlots)),
            contentMode: .fit
        )
    }

    // MARK: Clues

    private func rowSatisfied(_ r: Int) -> Bool {
        Rules.runs((0..<n).map { session.entries[r * n + $0] }) == puzzle.rowClues[r]
    }

    private func colSatisfied(_ c: Int) -> Bool {
        Rules.runs((0..<n).map { session.entries[$0 * n + c] }) == puzzle.columnClues[c]
    }

    private func clueColor(done: Bool, bad: Bool, active: Bool) -> Color {
        if bad { return Theme.conflict }
        if done { return .white.opacity(0.3) }
        return active ? puzzle.kind.secondaryColor : .white.opacity(0.9)
    }

    private func columnClues(cell: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<n, id: \.self) { c in
                let clue = puzzle.columnClues[c]
                let bad = !conflicts.isEmpty
                    && Rules.lineIsContradictory(clue: clue, line: (0..<n).map { session.entries[$0 * n + c] })
                VStack(spacing: 1) {
                    Spacer(minLength: 0)
                    ForEach(Array((clue.isEmpty ? [0] : clue).enumerated()), id: \.offset) { _, v in
                        Text("\(v)")
                            .font(.system(size: cell * 0.42, weight: .semibold, design: .rounded))
                            .minimumScaleFactor(0.5)
                    }
                }
                .foregroundStyle(clueColor(done: colSatisfied(c), bad: bad, active: selected.map { $0 % n == c } ?? false))
                .padding(.bottom, 4)
                .frame(width: cell, height: height)
                .background(c % 2 == 0 ? Color.white.opacity(0.04) : .clear)
                .accessibilityElement()
                .accessibilityLabel("Column \(c + 1) clue: \(clue.isEmpty ? "0" : clue.map(String.init).joined(separator: ", "))")
            }
        }
    }

    private func rowClues(cell: CGFloat, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<n, id: \.self) { r in
                let clue = puzzle.rowClues[r]
                let bad = !conflicts.isEmpty
                    && Rules.lineIsContradictory(clue: clue, line: (0..<n).map { session.entries[r * n + $0] })
                HStack(spacing: cell * 0.12) {
                    Spacer(minLength: 0)
                    ForEach(Array((clue.isEmpty ? [0] : clue).enumerated()), id: \.offset) { _, v in
                        Text("\(v)")
                            .font(.system(size: cell * 0.42, weight: .semibold, design: .rounded))
                            .minimumScaleFactor(0.5)
                    }
                }
                .foregroundStyle(clueColor(done: rowSatisfied(r), bad: bad, active: selected.map { $0 / n == r } ?? false))
                .padding(.trailing, 6)
                .frame(width: width, height: cell)
                .background(r % 2 == 0 ? Color.white.opacity(0.04) : .clear)
                .accessibilityElement()
                .accessibilityLabel("Row \(r + 1) clue: \(clue.isEmpty ? "0" : clue.map(String.init).joined(separator: ", "))")
            }
        }
    }

    // MARK: Grid

    private func gridView(cell: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.boardBackground)
            ForEach(0..<(n * n), id: \.self) { i in
                cellView(i, size: cell)
                    .frame(width: cell, height: cell)
                    .hintGlow(hintCells.contains(i), cornerRadius: cell * 0.14)
                    .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
            }
            NonogramGridLines(n: n).allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let value = session.entries[i]
        ZStack {
            if value == 1 {
                RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                    .fill(
                        LinearGradient(colors: [puzzle.kind.secondaryColor, puzzle.kind.color], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .padding(size * 0.06)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else if value == 0 {
                Image(systemName: "xmark")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: value)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(value == 1 ? "filled" : value == 0 ? "crossed" : "blank")")
        .accessibilityAction {
            onPaint(i, true)
            onEnd()
        }
    }
}

private struct NonogramGridLines: View {
    let n: Int

    var body: some View {
        Canvas { ctx, size in
            let step = size.width / CGFloat(n)
            for k in 1..<n {
                let bold = k % 5 == 0
                var p = Path()
                p.move(to: CGPoint(x: CGFloat(k) * step, y: 0))
                p.addLine(to: CGPoint(x: CGFloat(k) * step, y: size.height))
                p.move(to: CGPoint(x: 0, y: CGFloat(k) * step))
                p.addLine(to: CGPoint(x: size.width, y: CGFloat(k) * step))
                ctx.stroke(p, with: .color(bold ? Theme.gridLineBold : Theme.gridLine), lineWidth: bold ? 1.5 : 0.75)
            }
        }
    }
}
