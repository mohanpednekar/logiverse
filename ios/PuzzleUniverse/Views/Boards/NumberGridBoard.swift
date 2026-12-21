import PuzzleCore
import SwiftUI

/// Board for number-placement puzzles: Sudoku (with boxes), Futoshiki (with inequality signs
/// in the gaps), Latin squares and magic squares (plain cells with a thin gap, plus running
/// line totals beside each row, below each column and in the corner for the diagonals).
struct NumberGridBoard: View {
    let session: GameSession
    let selected: Int?
    let conflicts: Set<Int>
    let highlightPeers: Bool
    /// Colour line totals by the rules (over the total, or full and right). Follows the
    /// player's conflict-highlighting choice, and never compares against the solution.
    var showRuleColors = true
    /// Cells the current hint points at.
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var n: Int { puzzle.size }
    private var isSudoku: Bool { puzzle.kind == .sudoku }
    /// Gap between cells as a fraction of cell size (Futoshiki needs room for signs).
    private var gapRatio: CGFloat {
        switch puzzle.kind {
        case .sudoku: 0
        case .futoshiki: 0.42
        default: 0.08
        }
    }

    private var showsTotals: Bool { puzzle.magicConstant != nil }
    /// Room for the totals beside and below a magic square, as a fraction of cell size.
    private var marginRatio: CGFloat { showsTotals ? 0.95 : 0 }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let units = CGFloat(n) + CGFloat(n - 1) * gapRatio + (showsTotals ? gapRatio + marginRatio : 0)
            let cell = side / units
            let gap = cell * gapRatio
            let grid = CGFloat(n) * cell + CGFloat(n - 1) * gap
            ZStack(alignment: .topLeading) {
                // Cells are placed with offsets, which don't size the stack. This fixed-size
                // layer does, so the grid's top-left corner stays at the board's top-left
                // instead of the stack shrinking to one cell and being centred.
                Color.clear.frame(width: side, height: side)
                if isSudoku {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.boardBackground)
                }
                ForEach(0..<(n * n), id: \.self) { i in
                    cellView(i, size: cell)
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: isSudoku ? 2 : cell * 0.18)
                        .offset(x: CGFloat(i % n) * (cell + gap), y: CGFloat(i / n) * (cell + gap))
                }
                if isSudoku {
                    SudokuGridLines()
                        .allowsHitTesting(false)
                } else {
                    ForEach(puzzle.inequalities, id: \.self) { q in
                        inequalitySign(q, cell: cell, gap: gap)
                    }
                }
                if showsTotals {
                    lineTotals(cell: cell, gap: gap, grid: grid)
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    // Taps on the totals beside the grid select nothing.
                    guard value.location.x < grid, value.location.y < grid else { return }
                    let col = min(n - 1, max(0, Int(value.location.x / (cell + gap))))
                    let row = min(n - 1, max(0, Int(value.location.y / (cell + gap))))
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Line totals (magic squares)

    @ViewBuilder
    private func lineTotals(cell: CGFloat, gap: CGFloat, grid: CGFloat) -> some View {
        let groups = Rules.groups(of: puzzle)
        let margin = cell * marginRatio
        let outside = grid + gap + margin / 2
        let font = Font.system(size: min(cell * 0.36, 22), weight: .semibold, design: .rounded).monospacedDigit()
        ForEach(0..<n, id: \.self) { r in
            totalLabel(groups[r], name: "Row \(r + 1)", id: "magic-row-total-\(r)", font: font)
                .frame(width: margin, height: cell)
                .position(x: outside, y: CGFloat(r) * (cell + gap) + cell / 2)
        }
        ForEach(0..<n, id: \.self) { c in
            totalLabel(groups[n + c], name: "Column \(c + 1)", id: "magic-column-total-\(c)", font: font)
                .frame(width: cell, height: margin)
                .position(x: CGFloat(c) * (cell + gap) + cell / 2, y: outside)
        }
        VStack(spacing: 0) {
            totalLabel(groups[2 * n], name: "Diagonal from top left", id: "magic-diagonal-total-0",
                       font: font, arrow: "↘")
            totalLabel(groups[2 * n + 1], name: "Diagonal from top right", id: "magic-diagonal-total-1",
                       font: font, arrow: "↙")
        }
        .frame(width: margin + gap, height: margin + gap)
        .minimumScaleFactor(0.5)
        .position(x: outside, y: outside)
    }

    private func totalLabel(_ cells: [Int], name: String, id: String, font: Font, arrow: String? = nil) -> some View {
        let target = puzzle.magicConstant ?? 0
        let values = cells.compactMap { session.entries[$0] }
        let sum = values.reduce(0, +)
        let full = values.count == cells.count
        let color: Color
        if showRuleColors && full && sum == target {
            color = Theme.lineDone
        } else if showRuleColors && (sum > target || full) {
            color = Theme.conflict
        } else {
            color = .white.opacity(values.isEmpty ? 0.3 : 0.7)
        }
        return Text(arrow.map { "\($0)\(sum)" } ?? "\(sum)")
            .font(arrow == nil ? font : font.weight(.medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.2), value: sum)
            .accessibilityElement()
            .accessibilityLabel("\(name) total, \(sum) of \(target)\(full ? ", full" : "")")
            .accessibilityIdentifier(id)
    }

    private func isPeer(_ i: Int, of s: Int) -> Bool {
        let r = i / n, c = i % n, sr = s / n, sc = s % n
        if puzzle.kind == .knightsTour {
            // The squares a knight's move away: where the next and previous numbers can go.
            let dr = abs(r - sr), dc = abs(c - sc)
            return (dr == 1 && dc == 2) || (dr == 2 && dc == 1)
        }
        if r == sr || c == sc { return true }
        if puzzle.kind == .magicSquare {
            // The long diagonals are lines too.
            return (r == c && sr == sc) || (r + c == n - 1 && sr + sc == n - 1)
        }
        return isSudoku && r / 3 == sr / 3 && c / 3 == sc / 3
    }

    private func background(_ i: Int) -> Color {
        let accent = puzzle.kind.color
        if i == selected { return accent.opacity(0.55) }
        if conflicts.contains(i) { return Theme.conflict.opacity(0.28) }
        if let s = selected {
            if let v = session.entries[s], session.entries[i] == v { return accent.opacity(0.28) }
            if highlightPeers, isPeer(i, of: s) { return Color.white.opacity(isSudoku ? 0.07 : 0.12) }
        }
        return isSudoku ? .clear : Theme.boardBackground
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let given = session.isGiven(i)
        ZStack {
            RoundedRectangle(cornerRadius: isSudoku ? 0 : size * 0.18, style: .continuous)
                .fill(background(i))
            if !isSudoku {
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .strokeBorder(i == selected ? puzzle.kind.color : Theme.gridLine, lineWidth: i == selected ? 2 : 1)
            }
            if let v = session.entries[i] {
                Text("\(v)")
                    .font(.system(size: size * 0.58, weight: given ? .bold : .medium, design: .rounded))
                    .foregroundStyle(conflicts.contains(i) ? Theme.conflict : (given ? Theme.given : puzzle.kind.secondaryColor))
                    .transition(.scale.combined(with: .opacity))
            } else if !session.notes[i].isEmpty {
                NotesView(notes: session.notes[i], maxValue: puzzle.symbols.count, size: size, color: .white.opacity(0.75))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: session.entries[i])
        .accessibilityElement()
        .accessibilityLabel(NumberGridAccessibility.label(for: i, in: session, conflicts: conflicts))
        .accessibilityIdentifier("number-grid-cell-\(i)")
        .accessibilityAddTraits(given ? [] : .isButton)
        .accessibilityAddTraits(i == selected ? .isSelected : [])
        .accessibilityAction { onTap(i) }
    }

    private func inequalitySign(_ q: Inequality, cell: CGFloat, gap: CGFloat) -> some View {
        let a = min(q.less, q.greater), b = max(q.less, q.greater)
        let horizontal = b - a == 1
        let ra = CGFloat(a / n), ca = CGFloat(a % n)
        let x = horizontal ? ca * (cell + gap) + cell + gap / 2 : ca * (cell + gap) + cell / 2
        let y = horizontal ? ra * (cell + gap) + cell / 2 : ra * (cell + gap) + cell + gap / 2
        // The sign's point faces the smaller cell.
        let symbol: String
        if horizontal {
            symbol = q.less == a ? "chevron.left" : "chevron.right"
        } else {
            symbol = q.less == a ? "chevron.up" : "chevron.down"
        }
        let broken = session.entries[q.less].flatMap { l in session.entries[q.greater].map { l >= $0 } } ?? false
        return Image(systemName: symbol)
            .font(.system(size: gap * 0.62, weight: .heavy))
            .foregroundStyle(broken ? Theme.conflict : puzzle.kind.secondaryColor)
            .position(x: x, y: y)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Describes the same information shown on the board. Connecting each
/// inequality to both cells lets a player navigate in any VoiceOver order
/// without having to focus tiny, separate chevrons.
enum NumberGridAccessibility {
    static func label(for cell: Int, in session: GameSession, conflicts: Set<Int>) -> String {
        let puzzle = session.puzzle
        let n = puzzle.size
        var parts = ["Row \(cell / n + 1), column \(cell % n + 1)"]
        if let value = session.entries[cell] {
            parts.append(String(value))
            if session.isGiven(cell) { parts.append("given") }
        } else if !session.notes[cell].isEmpty {
            parts.append("notes \(session.notes[cell].sorted().map(String.init).joined(separator: " "))")
        } else {
            parts.append("empty")
        }
        if conflicts.contains(cell) { parts.append("conflict") }
        if puzzle.kind == .futoshiki {
            let clues = puzzle.inequalities.compactMap { inequality -> (neighbor: Int, relation: String)? in
                if inequality.less == cell { return (inequality.greater, "less than") }
                if inequality.greater == cell { return (inequality.less, "greater than") }
                return nil
            }.sorted { $0.neighbor < $1.neighbor }
            for clue in clues {
                parts.append("\(clue.relation) row \(clue.neighbor / n + 1), column \(clue.neighbor % n + 1)")
            }
        }
        return parts.joined(separator: ", ")
    }
}

struct NotesView: View {
    let notes: Set<Int>
    let maxValue: Int
    let size: CGFloat
    let color: Color

    var body: some View {
        let cols = maxValue <= 4 ? 2 : (maxValue <= 9 ? 3 : (maxValue <= 16 ? 4 : 5))
        let rows = (maxValue + cols - 1) / cols
        let scale: CGFloat = rows > 4 ? 0.17 : 0.22
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        let v = r * cols + c + 1
                        Text(v <= maxValue && notes.contains(v) ? "\(v)" : " ")
                            .font(.system(size: size * scale, weight: .semibold, design: .rounded))
                            .foregroundStyle(color)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(size * 0.06)
    }
}

private struct SudokuGridLines: View {
    var body: some View {
        Canvas { ctx, size in
            let step = size.width / 9
            for k in 1..<9 {
                let bold = k % 3 == 0
                var p = Path()
                p.move(to: CGPoint(x: CGFloat(k) * step, y: 0))
                p.addLine(to: CGPoint(x: CGFloat(k) * step, y: size.height))
                p.move(to: CGPoint(x: 0, y: CGFloat(k) * step))
                p.addLine(to: CGPoint(x: size.width, y: CGFloat(k) * step))
                ctx.stroke(p, with: .color(bold ? Theme.gridLineBold : Theme.gridLine), lineWidth: bold ? 2 : 0.75)
            }
            ctx.stroke(
                Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1), cornerRadius: 10),
                with: .color(Theme.gridLineBold), lineWidth: 2
            )
        }
    }
}
