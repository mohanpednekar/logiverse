import PuzzleCore
import SwiftUI

/// Map colouring: regions of a grid, outlined by thick borders. Choose a colour in the tray,
/// then tap a region to paint it. Each colour also has its own shape, so colour is never the
/// only cue.
struct MapBoard: View {
    let session: GameSession
    let conflicts: Set<Int>
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var n: Int { session.puzzle.size }
    private var regions: [Int] { session.puzzle.regions }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / CGFloat(n)
            ZStack(alignment: .topLeading) {
                ForEach(0..<(n * n), id: \.self) { i in
                    square(i, size: cell)
                        .frame(width: cell, height: cell)
                        .hintGlow(hintCells.contains(i), cornerRadius: 2)
                        .offset(x: CGFloat(i % n) * cell, y: CGFloat(i / n) * cell)
                }
                borders(cell: cell)
                    .stroke(Theme.gridLineBold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Theme.gridLineBold, lineWidth: 3)
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    let col = min(n - 1, max(0, Int(value.location.x / cell)))
                    let row = min(n - 1, max(0, Int(value.location.y / cell)))
                    onTap(row * n + col)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// Lines between neighbouring cells of different regions.
    private func borders(cell: CGFloat) -> Path {
        Path { path in
            guard regions.count == n * n else { return }
            for i in 0..<(n * n) {
                let r = i / n, c = i % n
                if c < n - 1, regions[i] != regions[i + 1] {
                    path.move(to: CGPoint(x: CGFloat(c + 1) * cell, y: CGFloat(r) * cell))
                    path.addLine(to: CGPoint(x: CGFloat(c + 1) * cell, y: CGFloat(r + 1) * cell))
                }
                if r < n - 1, regions[i] != regions[i + n] {
                    path.move(to: CGPoint(x: CGFloat(c) * cell, y: CGFloat(r + 1) * cell))
                    path.addLine(to: CGPoint(x: CGFloat(c + 1) * cell, y: CGFloat(r + 1) * cell))
                }
            }
        }
    }

    @ViewBuilder
    private func square(_ i: Int, size: CGFloat) -> some View {
        let given = session.isGiven(i)
        let value = session.entries[i]
        let bad = conflicts.contains(i)
        ZStack {
            Rectangle()
                .fill(value.map { MapPalette.color($0).opacity(given ? 1 : 0.85) } ?? Theme.boardBackground)
            Rectangle()
                .strokeBorder(Theme.gridLine, lineWidth: 0.5)
            if let value {
                Image(systemName: MapPalette.symbol(value))
                    .font(.system(size: size * 0.22, weight: given ? .bold : .regular))
                    .foregroundStyle(.black.opacity(given ? 0.45 : 0.3))
            }
            if bad {
                Rectangle()
                    .fill(Theme.conflict.opacity(0.35))
            }
        }
        .animation(.easeOut(duration: 0.2), value: value)
        .accessibilityElement()
        .accessibilityLabel("Row \(i / n + 1), column \(i % n + 1), \(value.map(MapPalette.name) ?? "uncoloured")\(given ? ", given" : "")\(bad ? ", matches a neighbour" : "")")
        .accessibilityIdentifier("map-cell-\(i)")
        .accessibilityAction { onTap(i) }
    }
}

/// The four map colours, each with its own shape.
enum MapPalette {
    static func color(_ value: Int) -> Color {
        switch value {
        case 1: Color(red: 1.0, green: 0.45, blue: 0.42)
        case 2: Color(red: 0.36, green: 0.66, blue: 1.0)
        case 3: Color(red: 0.42, green: 0.88, blue: 0.52)
        default: Color(red: 1.0, green: 0.84, blue: 0.34)
        }
    }

    static func symbol(_ value: Int) -> String {
        switch value {
        case 1: "circle.fill"
        case 2: "triangle.fill"
        case 3: "square.fill"
        default: "diamond.fill"
        }
    }

    static func name(_ value: Int) -> String {
        switch value {
        case 1: "red"
        case 2: "blue"
        case 3: "green"
        default: "yellow"
        }
    }
}

/// The four colours to paint with.
struct ColourTray: View {
    let colours: [Int]
    let selected: Int
    let onChoose: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            ForEach(colours, id: \.self) { value in
                Button { onChoose(value) } label: {
                    Image(systemName: MapPalette.symbol(value))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.black.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(MapPalette.color(value), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(.white, lineWidth: value == selected ? 3 : 0)
                        )
                        .scaleEffect(value == selected ? 1.05 : 1)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(MapPalette.name(value).capitalized)
                .accessibilityIdentifier("map-colour-\(value)")
                .accessibilityAddTraits(value == selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selected)
    }
}
