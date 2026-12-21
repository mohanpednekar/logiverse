import PuzzleCore
import SwiftUI

/// Explore: every puzzle type as a planet, in one grid that fits a screen. Tapping a planet
/// picks a difficulty for a fresh, generated puzzle.
struct ExploreView: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosing: PuzzleKind?

    var body: some View {
        TabScreen {
            TabHeader(title: "Explore", subtitle: "Start a fresh puzzle on any planet. Every one is provably solvable.")
            LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize), spacing: 10) {
                ForEach(PuzzleKind.allCases) { kind in
                    // Opening the difficulty sheet is navigation; the haptic comes when a game starts.
                    KindCard(kind: kind, solved: store.stats(for: kind).solved) { choosing = kind }
                }
            }
        }
        .sheet(item: $choosing) { kind in
            NewGameSheet(kind: kind) { difficulty in
                choosing = nil
                play(.new(kind, difficulty))
            }
            .presentationDetents([.fraction(0.62), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

private struct KindCard: View {
    let kind: PuzzleKind
    let solved: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 36

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PlanetDot(kind: kind, size: dot)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.displayName)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(solved > 0 ? "\(solved) solved" : kind.planetName)
                        .font(.caption)
                        .foregroundStyle(solved > 0 ? .white.opacity(0.6) : kind.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .cosmicCard(kind.color, radius: 16)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(kind.displayName), \(kind.planetName)\(solved > 0 ? ", \(solved) solved" : "")")
        .accessibilityIdentifier("explore-\(kind.rawValue)")
    }
}
