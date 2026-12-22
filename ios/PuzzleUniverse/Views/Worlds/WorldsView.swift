import PuzzleCore
import SwiftUI

/// Worlds: "Puzzles of the World", one region at a time. A row of region chips picks the
/// region and a compact grid shows its packs, so no region is ever more than a tap away and
/// the screen never becomes a long list. Driven entirely by `PackCatalog`: a new pack or
/// region in packs.json shows up here with no view changes.
struct WorldsView: View {
    var catalog: PackCatalog = .bundled
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosenRegionID: String?
    @State private var openPack: PuzzlePack?

    var body: some View {
        let region = currentRegion
        let complete = catalog.packs.filter { store.isComplete($0) }.count
        TabScreen {
            TabHeader(title: "Worlds", subtitle: "Puzzle packs from where each puzzle was born.") {
                Label("\(complete)/\(catalog.packs.count)", systemImage: "rosette")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .accessibilityLabel("\(complete) of \(catalog.packs.count) packs complete")
            }

            RegionPicker(regions: catalog.regions, selection: region?.id,
                         isComplete: { r in catalog.packs(in: r).allSatisfy { store.isComplete($0) } }) { id in
                // Choosing a region is navigation: no haptic (see HAPTICS.md).
                withAnimation(.snappy) { chosenRegionID = id }
            }

            if let region {
                LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: sizeClass, typeSize: typeSize, spacing: 12),
                          spacing: 12) {
                    ForEach(catalog.packs(in: region)) { pack in
                        PackCard(pack: pack, solved: store.solvedLevels(in: pack.id).count) { openPack = pack }
                    }
                }
                .id(region.id)
                .transition(.opacity)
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

    /// The region the player chose, or else the first one with a pack still to finish.
    private var currentRegion: PackRegion? {
        if let chosenRegionID, let chosen = catalog.regions.first(where: { $0.id == chosenRegionID }) {
            return chosen
        }
        return catalog.regions.first { r in catalog.packs(in: r).contains { !store.isComplete($0) } } ?? catalog.regions.first
    }
}

private struct RegionPicker: View {
    let regions: [PackRegion]
    let selection: String?
    let isComplete: (PackRegion) -> Bool
    let choose: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(regions) { region in
                        let selected = region.id == selection
                        Button { choose(region.id) } label: {
                            HStack(spacing: 6) {
                                if isComplete(region) {
                                    Image(systemName: "rosette").font(.caption.weight(.bold))
                                }
                                Text(region.name)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundStyle(selected ? Color.black : Color.white)
                            .background(selected ? Color(red: 0.78, green: 0.70, blue: 1.0) : Theme.panel, in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.panelStroke))
                        }
                        .buttonStyle(.plain)
                        .id(region.id)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("region-\(region.id)")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("region-picker")
            .onChange(of: selection) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
            }
        }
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
