import PuzzleCore
import SwiftUI

/// Board for number-placement puzzles: Sudoku (with boxes), Futoshiki (with inequality signs
/// in the gaps), Latin squares and magic squares (plain cells with a thin gap, plus running
/// line totals beside each row, below each column and in the corner for the diagonals),
/// knight's tours, Skyscrapers (tower clues on all four sides) and Dots (dots in the gaps).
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
    /// Grids drawn edge to edge with bold lines around boxes, regions or cages.
    private var isBlockGrid: Bool { [.sudoku, .jigsawSudoku, .sumCages, .cageMath].contains(puzzle.kind) }
    /// Gap between cells as a fraction of cell size (Futoshiki needs room for signs).
    private var gapRatio: CGFloat {
        switch puzzle.kind {
        case .sudoku, .jigsawSudoku, .sumCages, .cageMath: 0
        case .futoshiki: 0.42
        case .kropki: 0.3
        default: 0.08
        }
    }

    /// The region (jigsaw), box (sum cages) or cage (Cage Math) of each cell, for bold lines and
    /// peer highlights.
    private var blockRegions: [Int] {
        switch puzzle.kind {
        case .jigsawSudoku: return puzzle.layout ?? []
        case .sumCages:
            let (h, w) = n == 9 ? (3, 3) : (2, 3)
            return (0..<(n * n)).map { i in (i / n / h) * (n / w) + (i % n) / w }
        case .cageMath:
            // Cage Math draws its cages with bold lines, so each cage is a region here.
            var region = [Int](repeating: 0, count: n * n)
            for (k, cage) in (puzzle.cages ?? []).enumerated() { for c in cage.cells where c < n * n { region[c] = k } }
            return region
        default: return []
        }
    }

    private var showsTotals: Bool { puzzle.magicConstant != nil }
    /// Room for the totals beside and below a magic square, as a fraction of cell size.
    private var marginRatio: CGFloat { showsTotals ? 0.95 : 0 }
    /// Room for Skyscrapers clues on every side, as a fraction of cell size.
    private var clueRatio: CGFloat { puzzle.kind == .skyscrapers ? 0.75 : 0 }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let units = CGFloat(n) + CGFloat(n - 1) * gapRatio + (showsTotals ? gapRatio + marginRatio : 0) + 2 * clueRatio
            let cell = side / units
            let gap = cell * gapRatio
            let grid = CGFloat(n) * cell + CGFloat(n - 1) * gap
            let inset = cell * clueRatio
            ZStack(alignment: .topLeading) {
                // Cells are placed with offsets, which don't size the stack. This fixed-size
                // layer does, so the grid's top-left corner stays at the board's top-left
                // instead of the stack shrinking to one cell and being centred.
                Color.clear.frame(width: side, height: side)
                if isBlockGrid {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.boardBackground)
                }
                ForEach(0..<(n * n), id: \.self) { i in
                    cellView(i, size: cell)
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: isBlockGrid ? 2 : cell * 0.18)
                        .offset(x: inset + CGFloat(i % n) * (cell + gap), y: inset + CGFloat(i / n) * (cell + gap))
                }
                if puzzle.kind == .kropki {
                    kropkiDots(cell: cell, gap: gap)
                }
                if puzzle.kind == .skyscrapers {
                    towerClues(cell: cell, gap: gap, grid: grid, inset: inset)
                }
                if isSudoku {
                    SudokuGridLines()
                        .allowsHitTesting(false)
                } else if isBlockGrid {
                    RegionGridLines(n: n, regionOf: blockRegions, cages: puzzle.cages ?? [], dashed: puzzle.kind == .sumCages)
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
                    // Taps on the totals or clues around the grid select nothing.
                    let x = value.location.x - inset, y = value.location.y - inset
                    guard x >= 0, y >= 0, x < grid, y < grid else { return }
                    let col = min(n - 1, max(0, Int(x / (cell + gap))))
                    let row = min(n - 1, max(0, Int(y / (cell + gap))))
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Dots (Kropki)

    /// White dots between consecutive numbers, black dots between a number and its double.
    @ViewBuilder
    private func kropkiDots(cell: CGFloat, gap: CGFloat) -> some View {
        let layout = puzzle.layout ?? []
        let size = max(gap * 0.95, 8)
        ForEach(0..<min(layout.count, n * n), id: \.self) { i in
            let r = i / n, c = i % n
            let right = c < n - 1 ? layout[i] % 3 : 0
            let below = r < n - 1 ? layout[i] / 3 : 0
            if right > 0 {
                dotView(right, size: size)
                    .position(x: CGFloat(c) * (cell + gap) + cell + gap / 2, y: CGFloat(r) * (cell + gap) + cell / 2)
            }
            if below > 0 {
                dotView(below, size: size)
                    .position(x: CGFloat(c) * (cell + gap) + cell / 2, y: CGFloat(r) * (cell + gap) + cell + gap / 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func dotView(_ kind: Int, size: CGFloat) -> some View {
        Circle()
            .fill(kind == 1 ? Color.white : Color.black)
            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
            .frame(width: size, height: size)
    }

    // MARK: Tower clues (Skyscrapers)

    @ViewBuilder
    private func towerClues(cell: CGFloat, gap: CGFloat, grid: CGFloat, inset: CGFloat) -> some View {
        let font = Font.system(size: min(cell * 0.42, 24), weight: .bold, design: .rounded)
        let near = inset / 2, far = inset + grid + inset / 2
        let rows = puzzle.rowClues, cols = puzzle.columnClues
        ForEach(0..<n, id: \.self) { r in
            let y = inset + CGFloat(r) * (cell + gap) + cell / 2
            if rows.indices.contains(r), rows[r].count == 2 {
                clueLabel(rows[r][0], font: font, name: "Row \(r + 1) from the left").position(x: near, y: y)
                clueLabel(rows[r][1], font: font, name: "Row \(r + 1) from the right").position(x: far, y: y)
            }
        }
        ForEach(0..<n, id: \.self) { c in
            let x = inset + CGFloat(c) * (cell + gap) + cell / 2
            if cols.indices.contains(c), cols[c].count == 2 {
                clueLabel(cols[c][0], font: font, name: "Column \(c + 1) from the top").position(x: x, y: near)
                clueLabel(cols[c][1], font: font, name: "Column \(c + 1) from the bottom").position(x: x, y: far)
            }
        }
    }

    @ViewBuilder
    private func clueLabel(_ value: Int, font: Font, name: String) -> some View {
        if value > 0 {
            Text("\(value)")
                .font(font)
                .foregroundStyle(puzzle.kind.color)
                .accessibilityLabel("\(name): \(value) towers seen")
        }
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
        if [.jigsawSudoku, .sumCages, .cageMath].contains(puzzle.kind) {
            return blockRegions.indices.contains(i) && blockRegions.indices.contains(s) && blockRegions[i] == blockRegions[s]
        }
        return isSudoku && r / 3 == sr / 3 && c / 3 == sc / 3
    }

    private func background(_ i: Int) -> Color {
        let accent = puzzle.kind.color
        if i == selected { return accent.opacity(0.55) }
        if conflicts.contains(i) { return Theme.conflict.opacity(0.28) }
        if let s = selected {
            if let v = session.entries[s], session.entries[i] == v { return accent.opacity(0.28) }
            if highlightPeers, isPeer(i, of: s) { return Color.white.opacity(isBlockGrid ? 0.07 : 0.12) }
        }
        // Not `.clear`: a cell that draws nothing at all has no frame for VoiceOver to find.
        return isBlockGrid ? Color.white.opacity(0.001) : Theme.boardBackground
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let given = session.isGiven(i)
        ZStack {
            RoundedRectangle(cornerRadius: isBlockGrid ? 0 : size * 0.18, style: .continuous)
                .fill(background(i))
            if !isBlockGrid {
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
        // An empty cell of a block grid draws nothing; VoiceOver still needs its whole square.
        .contentShape(.accessibility, Rectangle())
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
        parts += clues(for: cell, in: puzzle)
        return parts.joined(separator: ", ")
    }

    /// What the board draws around a cell beyond its value: its jigsaw region, its cage, or the
    /// dots that join it to its neighbours, so VoiceOver players get every clue.
    static func clues(for cell: Int, in puzzle: Puzzle) -> [String] {
        let n = puzzle.size
        func place(_ i: Int) -> String { "row \(i / n + 1), column \(i % n + 1)" }
        switch puzzle.kind {
        case .jigsawSudoku:
            guard let layout = puzzle.layout, layout.indices.contains(cell) else { return [] }
            return ["region \(layout[cell] + 1)"]
        case .sumCages, .cageMath:
            guard let cage = puzzle.cages?.first(where: { $0.cells.contains(cell) }) else { return [] }
            let sign: String
            switch cage.operation {
            case .add: sign = cage.cells.count == 1 ? "" : " by adding"
            case .subtract: sign = " by subtracting"
            case .multiply: sign = " by multiplying"
            case .divide: sign = " by dividing"
            }
            let others = cage.cells.filter { $0 != cell }.map(place).joined(separator: " and ")
            return others.isEmpty ? ["cage of one cell, \(cage.target)"]
                : ["cage of \(cage.cells.count) cells making \(cage.target)\(sign), with \(others)"]
        case .kropki:
            guard let layout = puzzle.layout, layout.count == n * n else { return [] }
            var out: [String] = []
            func dot(_ code: Int, _ neighbour: Int) {
                if code == 1 { out.append("white dot with \(place(neighbour))") }
                if code == 2 { out.append("black dot with \(place(neighbour))") }
            }
            if cell / n > 0 { dot(layout[cell - n] / 3, cell - n) }
            if cell % n > 0 { dot(layout[cell - 1] % 3, cell - 1) }
            if cell % n < n - 1 { dot(layout[cell] % 3, cell + 1) }
            if cell / n < n - 1 { dot(layout[cell] / 3, cell + n) }
            return out
        default:
            return []
        }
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


/// Thin lines between cells, bold lines between regions (or boxes), and for sum cages a dashed
/// outline around each cage with its total in the top-left corner.
private struct RegionGridLines: View {
    let n: Int
    let regionOf: [Int]
    let cages: [Cage]
    /// Sum cages are dashed inside the box lines; Cage Math cages are the bold lines themselves.
    var dashed = true

    var body: some View {
        Canvas { ctx, size in
            let step = size.width / CGFloat(n)
            guard regionOf.count == n * n else { return }
            for i in 0..<(n * n) {
                let r = i / n, c = i % n
                if c < n - 1 {
                    var p = Path()
                    p.move(to: CGPoint(x: CGFloat(c + 1) * step, y: CGFloat(r) * step))
                    p.addLine(to: CGPoint(x: CGFloat(c + 1) * step, y: CGFloat(r + 1) * step))
                    let bold = regionOf[i] != regionOf[i + 1]
                    ctx.stroke(p, with: .color(bold ? Theme.gridLineBold : Theme.gridLine), lineWidth: bold ? 2.5 : 0.75)
                }
                if r < n - 1 {
                    var p = Path()
                    p.move(to: CGPoint(x: CGFloat(c) * step, y: CGFloat(r + 1) * step))
                    p.addLine(to: CGPoint(x: CGFloat(c + 1) * step, y: CGFloat(r + 1) * step))
                    let bold = regionOf[i] != regionOf[i + n]
                    ctx.stroke(p, with: .color(bold ? Theme.gridLineBold : Theme.gridLine), lineWidth: bold ? 2.5 : 0.75)
                }
            }
            // Cage outlines, drawn just inside each cage's edge.
            var cageOf = [Int](repeating: -1, count: n * n)
            for (k, cage) in cages.enumerated() { for cell in cage.cells where cell < n * n { cageOf[cell] = k } }
            let inset = step * 0.1
            let dash = StrokeStyle(lineWidth: 1, dash: [3, 3])
            for i in 0..<(n * n) where dashed && cageOf[i] >= 0 {
                let r = i / n, c = i % n
                let x0 = CGFloat(c) * step + inset, x1 = CGFloat(c + 1) * step - inset
                let y0 = CGFloat(r) * step + inset, y1 = CGFloat(r + 1) * step - inset
                func same(_ j: Int, _ ok: Bool) -> Bool { ok && cageOf[j] == cageOf[i] }
                var p = Path()
                if !same(i - n, r > 0) { p.move(to: CGPoint(x: x0, y: y0)); p.addLine(to: CGPoint(x: x1, y: y0)) }
                if !same(i + n, r < n - 1) { p.move(to: CGPoint(x: x0, y: y1)); p.addLine(to: CGPoint(x: x1, y: y1)) }
                if !same(i - 1, c > 0) { p.move(to: CGPoint(x: x0, y: y0)); p.addLine(to: CGPoint(x: x0, y: y1)) }
                if !same(i + 1, c < n - 1) { p.move(to: CGPoint(x: x1, y: y0)); p.addLine(to: CGPoint(x: x1, y: y1)) }
                ctx.stroke(p, with: .color(.white.opacity(0.55)), style: dash)
            }
            for cage in cages {
                guard let first = cage.cells.min() else { continue }
                let label = Text(cageLabel(cage))
                    .font(.system(size: max(8, step * 0.2), weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                ctx.draw(label, at: CGPoint(x: CGFloat(first % n) * step + inset * 1.4, y: CGFloat(first / n) * step + inset * 1.2),
                         anchor: .topLeading)
            }
            ctx.stroke(
                Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1), cornerRadius: 10),
                with: .color(Theme.gridLineBold), lineWidth: 2
            )
        }
        .accessibilityHidden(true)
    }

    private func cageLabel(_ cage: Cage) -> String {
        switch cage.operation {
        case .add: cage.cells.count == 1 ? "\(cage.target)" : "\(cage.target)+"
        case .subtract: "\(cage.target)−"
        case .multiply: "\(cage.target)×"
        case .divide: "\(cage.target)÷"
        }
    }
}
