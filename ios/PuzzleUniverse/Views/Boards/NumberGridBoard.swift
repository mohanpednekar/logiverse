import PuzzleCore
import SwiftUI

/// Board for number-placement puzzles: Sudoku (with boxes), Futoshiki (with inequality signs
/// in the gaps), Latin squares and magic squares (plain cells with a thin gap).
struct NumberGridBoard: View {
    let session: GameSession
    let selected: Int?
    let conflicts: Set<Int>
    let highlightPeers: Bool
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

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / (CGFloat(n) + CGFloat(n - 1) * gapRatio)
            let gap = cell * gapRatio
            ZStack(alignment: .topLeading) {
                if isSudoku {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.boardBackground)
                }
                ForEach(0..<(n * n), id: \.self) { i in
                    cellView(i, size: cell)
                        .frame(width: cell, height: cell)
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
            }
            .frame(width: side, height: side)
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

    private func isPeer(_ i: Int, of s: Int) -> Bool {
        let r = i / n, c = i % n, sr = s / n, sc = s % n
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
        let cols = maxValue <= 4 ? 2 : (maxValue <= 9 ? 3 : 4)
        let rows = (maxValue + cols - 1) / cols
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        let v = r * cols + c + 1
                        Text(v <= maxValue && notes.contains(v) ? "\(v)" : " ")
                            .font(.system(size: size * 0.22, weight: .semibold, design: .rounded))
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
