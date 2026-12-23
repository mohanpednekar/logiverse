import SwiftUI

/// The tab bar's own art: a ringed world, a rocket, a trophy and a space helmet, drawn for
/// Logiverse. Today has no drawing here; it shows the current level's `LevelBody`.
///
/// Each emblem is a stack of layers on a 48 by 48 board, back to front, so it stays sharp at any
/// size. Paths use the SVG letters M, L, C and Z with absolute coordinates.
/// `TabArtTests` checks that every layer draws something and stays on the board.
struct TabArt {
    struct Layer {
        let path: Path
        /// Runs from the top of the shape to its bottom; one colour is a plain fill.
        let colors: [Color]
        /// Draws an outline this wide instead of filling.
        let line: CGFloat?
        /// Keeps the layer inside this shape.
        let clip: Path?

        init(_ path: Path, _ colors: [UInt32], opacity: Double = 1, line: CGFloat? = nil, clip: Path? = nil) {
            self.path = path
            self.colors = colors.map { Color(hex: $0).opacity(opacity) }
            self.line = line
            self.clip = clip
        }
    }

    static let board: CGFloat = 48

    /// The light the emblem gives off when its tab is chosen.
    let glow: Color
    /// Turns the whole drawing around the middle of the board, in degrees.
    var tilt: Double = 0
    let layers: [Layer]

    // MARK: Worlds

    static let world = TabArt(glow: Color(hex: 0x4FD8C8), tilt: -20, layers: [
        Layer(trace("M4.5 24 C4.5 20 13 17 24 17 C35 17 43.5 20 43.5 24"), [0x9C7BFF], line: 3.2),
        Layer(disc(24, 24, 14.5), [0x7BE7FF, 0x2F86E8, 0x2A3FA8]),
        Layer(trace("M12 14 C18 10 24 9 28 11 C30 14 25 16 22 17 C20 21 15 20 12 24 C8 22 9 17 12 14 Z"), [0x8CF3A8, 0x35B98A], clip: disc(24, 24, 14.5)),
        Layer(trace("M31 17 C36 15 41 19 40 25 C38 30 33 28 31 24 C29 22 29 19 31 17 Z"), [0x6FE6A0, 0x2FA98A], clip: disc(24, 24, 14.5)),
        Layer(trace("M19 31 C24 27 30 31 30 35 C27 41 18 39 17 35 C17 33 18 32 19 31 Z"), [0x4FCB95, 0x23907F], clip: disc(24, 24, 14.5)),
        Layer(disc(18.5, 17.5, 4.2), [0xFFFFFF], opacity: 0.25, clip: disc(24, 24, 14.5)),
        Layer(trace("M4.5 24 C4.5 28 13 31 24 31 C35 31 43.5 28 43.5 24"), [0x2A1B66], opacity: 0.55, line: 5.4, clip: disc(24, 24, 14.5)),
        Layer(trace("M4.5 24 C4.5 28 13 31 24 31 C35 31 43.5 28 43.5 24"), [0xE3D2FF, 0xB08CFF], line: 3.2),
    ])

    // MARK: Expedition

    static let rocket = TabArt(glow: Color(hex: 0xFF8A5C), tilt: 35, layers: [
        Layer(trace("M19 33 C16 39 21 42 24 47.5 C27 42 32 39 29 33 Z"), [0xFFB13D, 0xFF5A36]),
        Layer(trace("M21.4 33 C20 37 22.6 39 24 42.5 C25.4 39 28 37 26.6 33 Z"), [0xFFF6C8, 0xFFD25A]),
        Layer(trace("M17 19 C11 23 8.5 28 9 35 L18 30.5 Z"), [0xFF7A6B, 0xC93A6E]),
        Layer(trace("M31 19 C37 23 39.5 28 39 35 L30 30.5 Z"), [0xFF7A6B, 0xC93A6E]),
        Layer(trace("M24 1.5 C32 8 34 18 31 31 L17 31 C14 18 16 8 24 1.5 Z"), [0xFFFFFF, 0xC9C6F2]),
        Layer(trace("M24 1.5 C32 8 34 18 31 31 L26 31 C29.5 19 28.5 9 24 1.5 Z"), [0x8E86D6], opacity: 0.45),
        Layer(trace("M24 1.5 C28 4.8 30.6 8.6 31.8 13 L16.2 13 C17.4 8.6 20 4.8 24 1.5 Z"), [0xFF8A6B, 0xE8486C]),
        Layer(disc(24, 20, 4.9), [0x4B3F9E]),
        Layer(disc(24, 20, 3.3), [0x9BF0FF, 0x3C9BE8]),
        Layer(trace("M17 30.5 L31 30.5 L29.5 34 L18.5 34 Z"), [0x5A4FB0, 0x3A2F80]),
    ])

    // MARK: League

    static let trophy = TabArt(glow: Color(hex: 0xFFC94D), layers: [
        Layer(trace("M13 11 C3.5 9 4 22 15.5 23.5"), [0xFFD668, 0xD98A2B], line: 3.2),
        Layer(trace("M35 11 C44.5 9 44 22 32.5 23.5"), [0xFFD668, 0xD98A2B], line: 3.2),
        Layer(trace("M21.8 28 L26.2 28 L28 37 L20 37 Z"), [0xE79A31, 0xFFCF5E]),
        Layer(trace("M12.5 6.5 L35.5 6.5 C36 20 32 30 24 30.5 C16 30 12 20 12.5 6.5 Z"), [0xFFF0A8, 0xFFC547, 0xE28B2C]),
        Layer(trace("M29.5 6.5 L35.5 6.5 C36 20 32 30 24 30.5 C28.5 26 30 17 29.5 6.5 Z"), [0xB8601C], opacity: 0.35),
        Layer(trace("M11 4 L37 4 C38 4 38.4 8.2 37 8.2 L11 8.2 C9.6 8.2 10 4 11 4 Z"), [0xFFF9DA, 0xFFCF5E]),
        Layer(disc(24, 17.5, 4.6), [0x8C6BFF, 0x4A2FB8]),
        Layer(trace("M16.6 19.6 C19 21.6 29.5 18.2 31.4 15.2"), [0xFFFFFF], line: 1.7),
        Layer(trace("M15 36 L33 36 C34.6 36 36.5 43 36 44 L12 44 C11.5 43 13.4 36 15 36 Z"), [0x7C64E0, 0x3B2A8C]),
        Layer(trace("M19 39.6 L29 39.6"), [0xFFD668], line: 2),
    ])

    // MARK: Profile

    static let helmet = TabArt(glow: Color(hex: 0x9FB4FF), layers: [
        Layer(trace("M37 11 L41 4.5"), [0xC9C6F2], line: 2),
        Layer(disc(41.4, 4.4, 2.8), [0xFFB13D, 0xFF5A36]),
        Layer(trace("M10 35 C17 41 31 41 38 35 L41 42.5 C32 48 16 48 7 42.5 Z"), [0xFF8A6B, 0xC93A6E]),
        Layer(disc(6.6, 23.5, 4.6), [0xA9A3E8, 0x5A4FB0]),
        Layer(disc(41.4, 23.5, 4.6), [0xA9A3E8, 0x5A4FB0]),
        Layer(disc(24, 22.5, 18), [0xFFFFFF, 0xE4E2FF, 0x9E98DC]),
        Layer(trace("M10 23 C10 14 15.5 11 24 11 C32.5 11 38 14 38 23 C38 32 32.5 35 24 35 C15.5 35 10 32 10 23 Z"), [0x5F54B8]),
        Layer(trace("M12 23 C12 15.5 16.5 13 24 13 C31.5 13 36 15.5 36 23 C36 30.5 31.5 33 24 33 C16.5 33 12 30.5 12 23 Z"), [0x1C1550, 0x5B36B8, 0xE66FC0]),
        Layer(trace("M14.5 22.5 C14.6 18 17.5 15.6 22 15.4 C18.8 17.4 17.4 20 17.2 24.5 C15.4 25.4 14.5 24.5 14.5 22.5 Z"), [0xFFFFFF], opacity: 0.8),
        Layer(disc(29.5, 19, 1.2), [0xFFFFFF]),
        Layer(disc(32, 24.5, 0.9), [0xFFFFFF]),
        Layer(disc(25.5, 25.5, 0.8), [0xFFFFFF]),
    ])

    // MARK: Paths

    private static func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    /// Reads an SVG path of absolute M, L, C and Z steps, separated by spaces.
    static func trace(_ steps: String) -> Path {
        var path = Path()
        var letter: Character = "M"
        var numbers: [CGFloat] = []
        for word in steps.split(separator: " ") {
            var digits = word
            if let first = word.first, first.isLetter {
                letter = first
                numbers = []
                digits = word.dropFirst()
                if letter == "Z" { path.closeSubpath() }
            }
            guard let number = Double(digits) else { continue }
            numbers.append(CGFloat(number))
            switch (letter, numbers.count) {
            case ("M", 2):
                path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
                numbers = []
            case ("L", 2):
                path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
                numbers = []
            case ("C", 6):
                path.addCurve(to: CGPoint(x: numbers[4], y: numbers[5]),
                              control1: CGPoint(x: numbers[0], y: numbers[1]), control2: CGPoint(x: numbers[2], y: numbers[3]))
                numbers = []
            default:
                break
            }
        }
        return path
    }
}

/// Draws a `TabArt` in a square `size` wide. Decorative: the tab says its name in words.
struct TabEmblem: View {
    let art: TabArt
    let size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            var ctx = context
            let unit: CGFloat = min(canvas.width, canvas.height) / TabArt.board
            let middle: CGFloat = TabArt.board / 2
            ctx.scaleBy(x: unit, y: unit)
            ctx.translateBy(x: middle, y: middle)
            ctx.rotate(by: .degrees(art.tilt))
            ctx.translateBy(x: -middle, y: -middle)
            for layer in art.layers { draw(layer, in: ctx) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(_ layer: TabArt.Layer, in context: GraphicsContext) {
        var ctx = context
        if let clip = layer.clip { ctx.clip(to: clip) }
        let box = layer.path.boundingRect
        let paint: GraphicsContext.Shading = .linearGradient(
            Gradient(colors: layer.colors),
            startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX, y: box.maxY))
        if let line = layer.line {
            ctx.stroke(layer.path, with: layer.colors.count == 1 ? .color(layer.colors[0]) : paint,
                       style: StrokeStyle(lineWidth: line, lineCap: .round))
        } else {
            ctx.fill(layer.path, with: layer.colors.count == 1 ? .color(layer.colors[0]) : paint)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
