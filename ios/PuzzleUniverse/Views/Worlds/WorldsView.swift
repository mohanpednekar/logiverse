import PuzzleCore
import SwiftUI

/// Worlds: "Puzzles of the World". Every pack in one scrolling grid, grouped under a header per
/// region, so the player sees the whole catalogue without tapping through regions that hold only a
/// pack or two. Driven entirely by `PackCatalog`: a new pack or region in packs.json shows up here
/// with no view changes.
struct WorldsView: View {
    var catalog: PackCatalog = .bundled
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var openPack: PuzzlePack?

    var body: some View {
        let complete = catalog.packs.filter { store.isComplete($0) }.count
        TabScreen {
            TabHeader(title: "Worlds", subtitle: "Puzzle packs from where each puzzle was born.") {
                Label("\(complete)/\(catalog.packs.count)", systemImage: "rosette")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .accessibilityLabel("\(complete) of \(catalog.packs.count) packs complete")
            }

            // Scrolling the list is navigation: no haptic (see HAPTICS.md).
            LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize, spacing: 12),
                      alignment: .leading, spacing: 12) {
                ForEach(catalog.regions) { region in
                    let packs = catalog.packs(in: region)
                    if !packs.isEmpty {
                        Section {
                            ForEach(packs) { pack in
                                PackCard(pack: pack, solved: store.solvedLevels(in: pack.id).count) { openPack = pack }
                            }
                        } header: {
                            RegionHeader(region: region,
                                         done: packs.filter { store.isComplete($0) }.count,
                                         total: packs.count)
                        }
                    }
                }
            }
        }
        .sheet(item: $openPack) { pack in
            PackSheet(pack: pack) { level in
                openPack = nil
                play(.pack(level.ref))
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
    }
}

/// A region's name over its packs, with how many of them are complete.
private struct RegionHeader: View {
    let region: PackRegion
    let done: Int
    let total: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(region.name)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
            if done == total {
                Image(systemName: "rosette")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(red: 0.78, green: 0.70, blue: 1.0))
            }
            Spacer(minLength: 0)
            Text("\(done)/\(total)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(region.name), \(done) of \(total) \(total == 1 ? "pack" : "packs") complete")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("region-\(region.id)")
    }
}

private struct PackCard: View {
    let pack: PuzzlePack
    let solved: Int
    let action: () -> Void

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }
    private var complete: Bool { solved >= pack.levels.count }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: -6) {
                    ForEach(pack.kinds.prefix(4), id: \.self) { k in PlanetDot(kind: k, size: 20) }
                    Spacer(minLength: 0)
                    if complete {
                        Image(systemName: "rosette").foregroundStyle(kind.color)
                    }
                }
                Text(pack.name)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text(pack.origin)
                    .font(.caption)
                    .foregroundStyle(kind.color)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    ProgressView(value: Double(min(solved, pack.levels.count)), total: Double(pack.levels.count))
                        .tint(kind.color)
                    Text("\(min(solved, pack.levels.count))/\(pack.levels.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cosmicCard(kind.color)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(pack.name), \(pack.origin), \(complete ? "complete" : "\(solved) of \(pack.levels.count) levels solved")")
        .accessibilityIdentifier("pack-\(pack.id)")
    }
}

/// A pack's story and its levels. Levels open in order; solved ones stay replayable.
/// The story starts folded to a few lines so the level grid is on screen straight away.
struct PackSheet: View {
    let pack: PuzzlePack
    let start: (PackLevel) -> Void
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showWholeStory = false

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }

    var body: some View {
        let solved = store.solvedLevels(in: pack.id)
        let policy = purchases.policy(for: store)
        let isOpen = { (level: PackLevel) in policy.access(to: level.ref).isPlayable }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    PlanetBadge(kind: kind, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.name).font(.title2.bold())
                        Text("\(pack.origin) · \(pack.kinds.map(\.displayName).joined(separator: ", "))")
                            .font(.subheadline)
                            .foregroundStyle(kind.color)
                    }
                }
                .padding(.top, 24)
                .padding(.trailing, 36)

                VStack(alignment: .leading, spacing: 4) {
                    Text(pack.blurb)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(showWholeStory ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                    // Unfolding the story is reading, not playing: no haptic.
                    Button(showWholeStory ? "Show less" : "Read the story") {
                        withAnimation(.snappy) { showWholeStory.toggle() }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(kind.color)
                    .accessibilityIdentifier("pack-story-toggle")
                }

                if let next = store.nextLevel(in: pack), !isOpen(next) {
                    PackUnlockPanel(pack: pack, today: DayKey(date: store.now())) { level in start(level) }
                } else if let next = store.nextLevel(in: pack) {
                    Button { start(next) } label: {
                        Label(solved.isEmpty ? "Start level 1" : "Play level \(next.number)", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(kind.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("pack-play-next")
                } else {
                    Label("Every level solved. Replay any of them below.", systemImage: "rosette")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(kind.color)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(pack.levels) { level in
                        LevelTile(level: level, solved: solved.contains(level.ref.index),
                                  unlocked: store.isUnlocked(level.ref), forSale: !isOpen(level)) { start(level) }
                    }
                }

                // Players who own the pack never see the panel; others see it once they reach
                // the paid levels, after the free opening.
                if let next = store.nextLevel(in: pack), isOpen(next), pack.levels.contains(where: { !isOpen($0) }) {
                    PackUnlockPanel(pack: pack, today: DayKey(date: store.now())) { level in start(level) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
    }
}

private struct LevelTile: View {
    let level: PackLevel
    let solved: Bool
    /// Reached in order: the first level, solved ones and the one after each solved one.
    let progressUnlocked: Bool
    /// Past the free opening and not yet bought.
    let forSale: Bool
    let action: () -> Void

    init(level: PackLevel, solved: Bool, unlocked: Bool, forSale: Bool, action: @escaping () -> Void) {
        self.level = level
        self.solved = solved
        self.progressUnlocked = unlocked
        self.forSale = forSale
        self.action = action
    }

    private var unlocked: Bool { progressUnlocked && !forSale }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if forSale && progressUnlocked {
                    Image(systemName: "lock.open.fill").font(.title3).foregroundStyle(.orange)
                } else if unlocked {
                    Text("\(level.number)")
                        .font(.title3.bold().monospacedDigit())
                } else {
                    Image(systemName: "lock.fill").font(.title3)
                }
                DifficultyStars(difficulty: level.difficulty, color: level.kind.color)
                    .scaleEffect(0.8)
                Image(systemName: solved ? "checkmark.seal.fill" : level.kind.symbol)
                    .font(.caption)
                    .foregroundStyle(solved ? .green : .white.opacity(0.5))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(level.kind.color.opacity(unlocked ? 0.16 : 0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(level.kind.color.opacity(unlocked ? 0.4 : 0.15)))
            .opacity(unlocked ? 1 : 0.55)
        }
        .buttonStyle(PressableStyle())
        // Locked levels can't be pressed, so they deliberately make no haptic.
        .disabled(!unlocked)
        .accessibilityLabel("Level \(level.number), \(level.kind.displayName), \(level.difficulty.displayName)\(solved ? ", solved" : forSale ? ", unlock to play" : unlocked ? "" : ", locked")")
        .accessibilityIdentifier("pack-level-\(level.number)")
    }
}
