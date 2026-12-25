import PuzzleCore
import SwiftUI

/// A maze: walls from the puzzle's layout, the player's path drawn as a glowing line through
/// marked cells. Tap or drag through cells to mark them, like painting a nonogram.
struct MazeBoard: View {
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
    private var layout: [Int] { puzzle.layout ?? Array(repeating: 15, count: puzzle.cellCount) }

    // Open-side bits, as stored in the puzzle's layout.
    private static let north = 1, east = 2, south = 4, west = 8

    /// The entrance opens through the left edge, the exit through the right.
    private var entrance: Int? { (0..<n).map { $0 * n }.first { layout[$0] & Self.west != 0 } }
    private var exit: Int? { (0..<n).map { $0 * n + n - 1 }.first { layout[$0] & Self.east != 0 } }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                // Fixes the stack's size so offset cells line up with the board's corner.
                Color.clear.frame(width: side, height: side)
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.boardBackground)
                pathLayer(cell: cell)
                wallLayer(cell: cell)
                endMarkers(cell: cell)
                hintLayer(cell: cell)
                accessibilityCells(cell: cell)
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

    private func center(_ i: Int, _ cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(i % n) + 0.5) * cell, y: (CGFloat(i / n) + 0.5) * cell)
    }

    private func pathLayer(cell: CGFloat) -> some View {
        let entries = session.entries
        let color = puzzle.kind.color
        let bad = conflicts
        let layout = self.layout
        let n = self.n
        return Canvas { ctx, _ in
            var links = Path()
            for i in 0..<(n * n) where entries[i] == 1 {
                // Join each marked cell to marked neighbours through open sides (east and south
                // only, so every link is drawn once).
                if i % n < n - 1, layout[i] & Self.east != 0, entries[i + 1] == 1 {
                    links.move(to: center(i, cell))
                    links.addLine(to: center(i + 1, cell))
                }
                if i / n < n - 1, layout[i] & Self.south != 0, entries[i + n] == 1 {
                    links.move(to: center(i, cell))
                    links.addLine(to: center(i + n, cell))
                }
            }
            ctx.stroke(links, with: .color(color.opacity(0.85)),
                       style: StrokeStyle(lineWidth: cell * 0.34, lineCap: .round, lineJoin: .round))
            for i in 0..<(n * n) where entries[i] == 1 {
                let p = center(i, cell), r = cell * 0.22
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(bad.contains(i) ? Theme.conflict : puzzle.kind.secondaryColor))
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.15), value: entries)
    }

    private func wallLayer(cell: CGFloat) -> some View {
        let layout = self.layout
        let n = self.n
        return Canvas { ctx, _ in
            var walls = Path()
            for i in 0..<(n * n) {
                let x = CGFloat(i % n) * cell, y = CGFloat(i / n) * cell
                if layout[i] & Self.north == 0 {
                    walls.move(to: CGPoint(x: x, y: y))
                    walls.addLine(to: CGPoint(x: x + cell, y: y))
                }
                if layout[i] & Self.west == 0 {
                    walls.move(to: CGPoint(x: x, y: y))
                    walls.addLine(to: CGPoint(x: x, y: y + cell))
                }
                if i / n == n - 1, layout[i] & Self.south == 0 {
                    walls.move(to: CGPoint(x: x, y: y + cell))
                    walls.addLine(to: CGPoint(x: x + cell, y: y + cell))
                }
                if i % n == n - 1, layout[i] & Self.east == 0 {
                    walls.move(to: CGPoint(x: x + cell, y: y))
                    walls.addLine(to: CGPoint(x: x + cell, y: y + cell))
                }
            }
            ctx.stroke(walls, with: .color(.white.opacity(0.8)),
                       style: StrokeStyle(lineWidth: max(2, cell * 0.09), lineCap: .round))
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func endMarkers(cell: CGFloat) -> some View {
        if let entrance {
            Image(systemName: "arrow.right")
                .font(.system(size: cell * 0.42, weight: .heavy))
                .foregroundStyle(Theme.given)
                .position(center(entrance, cell))
                .allowsHitTesting(false)
        }
        if let exit {
            Image(systemName: "flag.checkered")
                .font(.system(size: cell * 0.42, weight: .heavy))
                .foregroundStyle(Theme.given)
                .position(center(exit, cell))
                .allowsHitTesting(false)
        }
    }

    /// The squares the current hint points at, drawn over the walls and path.
    private func hintLayer(cell: CGFloat) -> some View {
        ForEach(hintCells.sorted(), id: \.self) { i in
            Color.clear
                .frame(width: cell, height: cell)
                .hintGlow(true, cornerRadius: cell * 0.2)
                .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Invisible cells that describe the maze to VoiceOver and let it mark the path.
    private func accessibilityCells(cell: CGFloat) -> some View {
        ForEach(0..<(n * n), id: \.self) { i in
            Color.clear
                .frame(width: cell, height: cell)
                .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
                .accessibilityElement()
                .accessibilityLabel(accessibilityLabel(i))
                .accessibilityIdentifier("maze-cell-\(i)")
                .accessibilityAddTraits(session.isGiven(i) ? [] : .isButton)
                .accessibilityAction {
                    onPaint(i, true)
                    onEnd()
                }
        }
    }

    private func accessibilityLabel(_ i: Int) -> String {
        var parts = ["Row \(i / n + 1), column \(i % n + 1)"]
        if i == entrance { parts.append("entrance") }
        if i == exit { parts.append("exit") }
        parts.append(session.entries[i] == 1 ? "on your path" : "not on your path")
        let open = layout[i]
        let sides = [(Self.north, "north"), (Self.east, "east"), (Self.south, "south"), (Self.west, "west")]
            .filter { open & $0.0 != 0 }.map { $0.1 }
        parts.append(sides.isEmpty ? "walled in" : "open to the " + sides.joined(separator: ", "))
        if conflicts.contains(i) { parts.append("path branches here") }
        if hintCells.contains(i) { parts.append("the hint points here") }
        return parts.joined(separator: ", ")
    }
}
