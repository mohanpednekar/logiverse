import PuzzleCore
import SwiftUI

enum Theme {
    static let space = Color(red: 0.035, green: 0.031, blue: 0.094)
    static let spaceTop = Color(red: 0.11, green: 0.07, blue: 0.27)
    static let panel = Color.white.opacity(0.07)
    static let panelStroke = Color.white.opacity(0.12)
    /// Filled bars of a `DifficultyBadge` where no puzzle colour applies.
    static let difficultyTint = Color(red: 0.69, green: 0.58, blue: 1.0)
    static let boardBackground = Color(red: 0.09, green: 0.08, blue: 0.18)
    static let gridLine = Color.white.opacity(0.16)
    static let gridLineBold = Color.white.opacity(0.55)
    static let given = Color.white
    static let conflict = Color(red: 1.0, green: 0.38, blue: 0.42)
    /// A line that is full and follows the rules (e.g. a magic square line that hits its total).
    static let lineDone = Color(red: 0.42, green: 0.92, blue: 0.62)
    /// Where a hint points.
    static let hint = Color(red: 1.0, green: 0.86, blue: 0.35)
}

extension PuzzleKind {
    /// Each puzzle type is a planet with its own palette.
    var color: Color {
        switch self {
        case .sudoku: Color(red: 0.36, green: 0.62, blue: 1.0)
        case .futoshiki: Color(red: 0.70, green: 0.48, blue: 1.0)
        case .takuzu: Color(red: 1.0, green: 0.70, blue: 0.30)
        case .nonogram: Color(red: 1.0, green: 0.42, blue: 0.68)
        case .latinSquare: Color(red: 0.26, green: 0.84, blue: 0.72)
        case .magicSquare: Color(red: 0.98, green: 0.84, blue: 0.36)
        case .maze: Color(red: 0.55, green: 0.88, blue: 0.36)
        case .pegSolitaire: Color(red: 1.0, green: 0.50, blue: 0.45)
        case .shapeFit: Color(red: 0.42, green: 0.84, blue: 0.98)
        case .sowing: Color(red: 0.86, green: 0.66, blue: 0.40)
        case .queens: Color(red: 0.92, green: 0.56, blue: 0.98)
        case .mapColouring: Color(red: 0.40, green: 0.80, blue: 0.62)
        case .knightsTour: Color(red: 0.62, green: 0.70, blue: 1.0)
        case .storehouseSowing: Color(red: 0.62, green: 0.82, blue: 0.40)
        case .towerOfHanoi: Color(red: 1.0, green: 0.58, blue: 0.30)
        case .waterJugs: Color(red: 0.30, green: 0.76, blue: 1.0)
        case .skyscrapers: Color(red: 0.56, green: 0.64, blue: 0.98)
        case .kropki: Color(red: 0.92, green: 0.92, blue: 0.96)
        case .jigsawSudoku: Color(red: 0.98, green: 0.52, blue: 0.62)
        case .sumCages: Color(red: 0.98, green: 0.84, blue: 0.36)
        case .cageMath: Color(red: 0.46, green: 0.90, blue: 0.56)
        case .lightUp: Color(red: 1.0, green: 0.86, blue: 0.36)
        case .loneNumbers: Color(red: 0.50, green: 0.80, blue: 0.98)
        case .slidingTiles: Color(red: 0.40, green: 0.85, blue: 0.82)
        }
    }

    var secondaryColor: Color {
        switch self {
        case .sudoku: Color(red: 0.16, green: 0.86, blue: 0.95)
        case .futoshiki: Color(red: 0.98, green: 0.45, blue: 0.85)
        case .takuzu: Color(red: 1.0, green: 0.42, blue: 0.30)
        case .nonogram: Color(red: 0.75, green: 0.36, blue: 1.0)
        case .latinSquare: Color(red: 0.45, green: 0.78, blue: 1.0)
        case .magicSquare: Color(red: 1.0, green: 0.60, blue: 0.40)
        case .maze: Color(red: 0.95, green: 0.98, blue: 0.55)
        case .pegSolitaire: Color(red: 1.0, green: 0.82, blue: 0.62)
        case .shapeFit: Color(red: 0.72, green: 0.95, blue: 1.0)
        case .sowing: Color(red: 0.98, green: 0.86, blue: 0.56)
        case .queens: Color(red: 0.98, green: 0.80, blue: 0.40)
        case .mapColouring: Color(red: 1.0, green: 0.62, blue: 0.48)
        case .knightsTour: Color(red: 0.86, green: 0.94, blue: 1.0)
        case .storehouseSowing: Color(red: 0.95, green: 0.92, blue: 0.62)
        case .towerOfHanoi: Color(red: 1.0, green: 0.86, blue: 0.50)
        case .waterJugs: Color(red: 0.70, green: 0.92, blue: 1.0)
        case .skyscrapers: Color(red: 1.0, green: 0.74, blue: 0.50)
        case .kropki: Color(red: 0.60, green: 0.60, blue: 0.70)
        case .jigsawSudoku: Color(red: 0.52, green: 0.86, blue: 0.80)
        case .sumCages: Color(red: 0.86, green: 0.48, blue: 0.94)
        case .cageMath: Color(red: 0.98, green: 0.62, blue: 0.36)
        case .lightUp: Color(red: 0.40, green: 0.40, blue: 0.62)
        case .loneNumbers: Color(red: 0.94, green: 0.56, blue: 0.70)
        case .slidingTiles: Color(red: 0.30, green: 0.60, blue: 0.86)
        }
    }

    var symbol: String {
        switch self {
        case .sudoku: "square.grid.3x3.fill"
        case .futoshiki: "lessthan"
        case .takuzu: "circle.lefthalf.filled"
        case .nonogram: "paintbrush.pointed.fill"
        case .latinSquare: "tablecells.fill"
        case .magicSquare: "sum"
        case .maze: "arrow.triangle.turn.up.right.diamond.fill"
        case .pegSolitaire: "circle.grid.cross.fill"
        case .shapeFit: "puzzlepiece.fill"
        case .sowing: "leaf.fill"
        case .queens: "crown.fill"
        case .mapColouring: "map.fill"
        case .knightsTour: "point.topleft.down.to.point.bottomright.curvepath.fill"
        case .storehouseSowing: "tray.2.fill"
        case .towerOfHanoi: "square.stack.3d.up.fill"
        case .waterJugs: "drop.fill"
        case .skyscrapers: "building.2.fill"
        case .kropki: "circle.circle.fill"
        case .jigsawSudoku: "puzzlepiece.fill"
        case .sumCages: "plus.square.dashed"
        case .cageMath: "plusminus.circle.fill"
        case .lightUp: "lightbulb.fill"
        case .loneNumbers: "circle.grid.3x3.fill"
        case .slidingTiles: "square.grid.3x3.fill"
        }
    }

    var planetName: String {
        switch self {
        case .sudoku: "Planet Nine"
        case .futoshiki: "The Inequal Moons"
        case .takuzu: "Binary Star"
        case .nonogram: "Pixel Nebula"
        case .latinSquare: "The Officers' Ring"
        case .magicSquare: "Turtle Shell Cluster"
        case .maze: "The Labyrinth Belt"
        case .pegSolitaire: "Solitaire Station"
        case .shapeFit: "Seven Board Nebula"
        case .sowing: "The Seed Ring"
        case .queens: "The Queens' Court"
        case .mapColouring: "The Four Colour Globe"
        case .knightsTour: "The Knight's Orbit"
        case .storehouseSowing: "The Storehouse Isles"
        case .towerOfHanoi: "The Brahma Towers"
        case .waterJugs: "The Water Moons"
        case .skyscrapers: "Skyline Station"
        case .kropki: "The Dotted Rings"
        case .jigsawSudoku: "The Jigsaw Nebula"
        case .sumCages: "The Cage Cluster"
        case .cageMath: "The Arithmetic Moons"
        case .lightUp: "The Lantern Belt"
        case .loneNumbers: "The Lone Stars"
        case .slidingTiles: "The Sliding Mosaic"
        }
    }
}

extension Difficulty {
    /// 1 to 5, easiest first: how many bars `DifficultyBadge` fills.
    var level: Int {
        switch self {
        case .beginner: 1
        case .easy: 2
        case .medium: 3
        case .hard: 4
        case .expert: 5
        }
    }
}

extension TimeInterval {
    var clockString: String {
        let total = Int(self)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// A slowly twinkling starfield drawn with Canvas; cheap enough to sit behind every screen.
struct StarfieldBackground: View {
    var accent: Color = .purple

    private struct Star {
        let x: Double, y: Double, r: Double, phase: Double, speed: Double
    }

    private static let stars: [Star] = {
        var rng = SeededRandom(seed: 2026)
        return (0..<140).map { _ in
            Star(x: rng.unit(), y: rng.unit(), r: 0.5 + rng.unit() * 1.4, phase: rng.unit() * .pi * 2, speed: 0.4 + rng.unit())
        }
    }()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sky) private var sky

    var body: some View {
        ZStack {
            LinearGradient(colors: [sky.top, sky.bottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [sky.glow.opacity(0.22), .clear], center: .topLeading, startRadius: 10, endRadius: 600)
            RadialGradient(colors: [accent.opacity(0.28), .clear], center: .topTrailing, startRadius: 10, endRadius: 520)
            if sky.isAnimatedJourney {
                TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion)) { context in
                    let phase = reduceMotion ? 0.0 : context.date.timeIntervalSinceReferenceDate / 8
                    let center = UnitPoint(x: 0.5 + 0.32 * sin(phase), y: 0.38 + 0.22 * cos(phase))
                    RadialGradient(colors: [sky.glow.opacity(0.24), .clear], center: center, startRadius: 0, endRadius: 520)
                }
                .accessibilityHidden(true)
            }
            TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    for star in Self.stars {
                        let twinkle = reduceMotion ? 0.8 : 0.55 + 0.45 * sin(t * star.speed + star.phase)
                        let rect = CGRect(x: star.x * size.width, y: star.y * size.height, width: star.r * 2, height: star.r * 2)
                        ctx.fill(Path(ellipseIn: rect), with: .color(sky.star.opacity(twinkle)))
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// The round "planet" emblem used for each puzzle type.
struct PlanetBadge: View {
    let kind: PuzzleKind
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [kind.secondaryColor, kind.color, kind.color.opacity(0.6)],
                        center: UnitPoint(x: 0.3, y: 0.25), startRadius: 1, endRadius: size * 0.75
                    )
                )
                .shadow(color: kind.color.opacity(0.6), radius: size * 0.2)
            Ellipse()
                .stroke(Color.white.opacity(0.55), lineWidth: max(1.5, size * 0.04))
                .frame(width: size * 1.45, height: size * 0.38)
                .rotationEffect(.degrees(-18))
            Image(systemName: kind.symbol)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(.white)
                .shadow(radius: 2)
        }
        .frame(width: size * 1.45, height: size)
        .accessibilityHidden(true)
    }
}

/// Frosted panel used for cards across the app.
struct Panel<Content: View>: View {
    var tint: Color = .white
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.panelStroke))
    }
}

/// A puzzle's difficulty as a word beside a small rising meter (filled bars out of five).
/// Shape and word both carry the tier, so it reads without colour, and it never uses stars:
/// stars belong to the streak, not to ratings.
struct DifficultyBadge: View {
    let difficulty: Difficulty
    var color: Color = Theme.difficultyTint
    /// Leave the word out where a row already names the tier.
    var showsLabel = true
    @ScaledMetric(relativeTo: .caption2) private var barHeight: CGFloat = 10

    var body: some View {
        HStack(spacing: 5) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(1...Difficulty.allCases.count, id: \.self) { bar in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(bar <= difficulty.level ? color : .white.opacity(0.22))
                        .frame(width: barHeight * 0.3, height: barHeight * (0.2 + 0.2 * CGFloat(bar)))
                }
            }
            if showsLabel {
                Text(difficulty.displayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(difficulty.displayName) difficulty")
    }
}
