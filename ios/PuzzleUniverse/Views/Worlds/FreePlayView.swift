import PuzzleCore
import SwiftUI

/// Free play at the top of Worlds: one row of planets to swipe along, strung on an orbit, so it
/// adds a hand's height to the page however many puzzle types there are. *All puzzles* opens the
/// full page (`FreePlayView`). Swiping the row and opening either is navigation: no haptic.
struct FreePlayShelf: View {
    @Environment(ProgressStore.self) private var store
    @Environment(\.adaptiveNavigation) private var navigation
    @State private var choosing: PuzzleKind?
    @ScaledMetric(relativeTo: .footnote) private var tile: CGFloat = 88
    @ScaledMetric(relativeTo: .subheadline) private var planet = KindCard.planetSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Side by side where they fit; at large text sizes, one above the other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    SectionTitle(text: "Free play").lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                    allLink
                }
                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "Free play")
                    allLink
                }
            }
            if navigation.isSide {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 8)], spacing: 12) {
                    ForEach(FreePlayView.plain(internalPreview: store.allowsInternalPuzzlePreview)) { kind in
                        KindCard(kind: kind, solved: store.stats(for: kind).solved, id: "free-play-shelf") { choosing = kind }
                    }
                }
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(FreePlayView.plain(internalPreview: store.allowsInternalPuzzlePreview)) { kind in
                            KindCard(kind: kind, solved: store.stats(for: kind).solved, id: "free-play-shelf") { choosing = kind }
                                .frame(width: tile)
                        }
                    }
                    .background(alignment: .top) {
                        Capsule().fill(.white.opacity(0.16)).frame(height: 1.5).padding(.top, KindCard.margin + planet / 2)
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                // The row runs to the edges of the screen, past the page's margins.
                .padding(.horizontal, -20)
            }
        }
        .newGameSheet($choosing)
    }

    private var allLink: some View {
        NavigationLink {
            FreePlayView()
        } label: {
            HStack(spacing: 4) {
                Text("All \((store.allowsInternalPuzzlePreview ? PuzzleKind.internalSoloKindsV1 : PuzzleKind.releasedKindsV1).count) puzzles").font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right").font(.caption.weight(.bold))
            }
            .lineLimit(1)
            .foregroundStyle(.white.opacity(0.75))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("worlds-free-play")
    }
}

/// Free play in full, opened from Worlds: every puzzle type as a planet, three to a row. Tapping
/// a planet picks a difficulty for a fresh, generated puzzle, or carries on an unfinished one.
struct FreePlayView: View {
    /// Types known by a generic name.
    static func plain(internalPreview: Bool) -> [PuzzleKind] { (internalPreview ? PuzzleKind.internalSoloKindsV1 : PuzzleKind.releasedKindsV1).filter { !$0.isBranded } }
    /// Types sold under a brand name sit apart, each with a credit to its creator and brand.
    static let branded = PuzzleKind.releasedKindsV1.filter(\.isBranded)

    @Environment(ProgressStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosing: PuzzleKind?

    var body: some View {
        TabScreen(title: "Free play") {
            grid(Self.plain(internalPreview: store.allowsInternalPuzzlePreview))
            if !Self.branded.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Named puzzles").font(.headline)
                    Text("Creator and brand credits in puzzle details.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                grid(Self.branded)
            }
        }
        .newGameSheet($choosing)
    }

    private func grid(_ kinds: [PuzzleKind]) -> some View {
        LazyVGrid(columns: tileColumns(compact: 3, regular: 5, sizeClass: sizeClass, typeSize: typeSize, spacing: 8), spacing: 14) {
            ForEach(kinds) { kind in
                // Opening the difficulty sheet is navigation; the haptic comes when a game starts.
                KindCard(kind: kind, solved: store.stats(for: kind).solved, id: "free-play") { choosing = kind }
            }
        }
    }
}

private extension View {
    /// The difficulty sheet for the chosen planet, which starts the game.
    func newGameSheet(_ choosing: Binding<PuzzleKind?>) -> some View { modifier(NewGameSheetHost(choosing: choosing)) }
}

private struct NewGameSheetHost: ViewModifier {
    @Binding var choosing: PuzzleKind?
    @Environment(\.playGame) private var play
    @State private var selectedRoute: GameRoute?

    func body(content: Content) -> some View {
        content.sheet(item: $choosing, onDismiss: {
            if let route = selectedRoute {
                selectedRoute = nil
                play(route)
            }
        }) { kind in
            NewGameSheet(kind: kind) { difficulty in
                selectedRoute = .new(kind, difficulty)
                choosing = nil
            } resume: { id in
                selectedRoute = .resume(id)
                choosing = nil
            }
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

/// A puzzle type as a planet floating in space, with no card around it, so types never look like
/// the pack postcards on Worlds.
private struct KindCard: View {
    let kind: PuzzleKind
    let solved: Int
    /// Tells the shelf's planets from the full page's.
    let id: String
    let action: () -> Void
    static let planetSize: CGFloat = 42
    /// The space above and below the planet.
    static let margin: CGFloat = 6
    @ScaledMetric(relativeTo: .subheadline) private var planet = KindCard.planetSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PlanetBadge(kind: kind, size: planet)
                    .padding(.vertical, Self.margin)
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
        .accessibilityIdentifier("\(id)-\(kind.rawValue)")
    }
}
