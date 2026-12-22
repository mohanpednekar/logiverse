import PuzzleCore
import SwiftUI

/// Explore: every puzzle type as a planet floating in space, three to a row, with no card around
/// it, so puzzle types never look like the packs on Worlds or the daily tiles on Today. Tapping a
/// planet picks a difficulty for a fresh, generated puzzle.
struct ExploreView: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosing: PuzzleKind?

    var body: some View {
        TabScreen {
            TabHeader(title: "Explore", subtitle: "Start a fresh puzzle on any planet. Every one is provably solvable.")
            grid(PuzzleKind.allCases.filter { !$0.isBranded })
            // Types sold under a brand name sit apart, each with a credit to its creator and brand.
            let branded = PuzzleKind.allCases.filter(\.isBranded)
            if !branded.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Named puzzles").font(.headline)
                    Text("Puzzles best known by a brand name. Each one credits its creator and brand.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                grid(branded)
            }
        }
        .sheet(item: $choosing) { kind in
            NewGameSheet(kind: kind) { difficulty in
                choosing = nil
                play(.new(kind, difficulty))
            } startAdUnlocked: { difficulty in
                choosing = nil
                play.adUnlocked(.new(kind, difficulty))
            }
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

extension ExploreView {
    private func grid(_ kinds: [PuzzleKind]) -> some View {
        LazyVGrid(columns: tileColumns(compact: 3, regular: 5, sizeClass: sizeClass, typeSize: typeSize, spacing: 8), spacing: 14) {
            ForEach(kinds) { kind in
                // Opening the difficulty sheet is navigation; the haptic comes when a game starts.
                KindCard(kind: kind, solved: store.stats(for: kind).solved) { choosing = kind }
            }
        }
    }
}

private struct KindCard: View {
    let kind: PuzzleKind
    let solved: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var planet: CGFloat = 42

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PlanetBadge(kind: kind, size: planet)
                    .padding(.vertical, 6)
                Text(kind.displayName)
                    .font(.footnote.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                Text(solved > 0 ? "\(solved) solved" : kind.planetName)
                    .font(.caption2)
                    .foregroundStyle(solved > 0 ? .white.opacity(0.6) : kind.color)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(kind.displayName), \(kind.planetName)\(solved > 0 ? ", \(solved) solved" : "")")
        .accessibilityIdentifier("explore-\(kind.rawValue)")
    }
}
