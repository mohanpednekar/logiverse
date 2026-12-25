import PuzzleCore
import SwiftUI

/// Explore combines individual Free Play with Worlds, the themed collections.
/// Every pack remains in one scrolling grid, grouped under a header per
/// region, so the player sees the whole catalogue without tapping through regions that hold only a
/// pack or two. Driven entirely by `PackCatalog`: a new pack or region in packs.json shows up here
/// with no view changes.
struct WorldsView: View {
    var catalog: PackCatalog = .bundled
    @Environment(ProgressStore.self) private var store
    @Environment(\.playGame) private var play
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.shoulderHUD) private var shoulderHUD
    @Environment(\.adaptiveNavigation) private var navigation
    @State private var openPack: PuzzlePack?
    @State private var selectedLevel: PackLevelRef?

    var body: some View {
        let complete = catalog.packs.reduce(0) { $0 + (WorldCollectionID.parse(store.activeWorldCollection($1, catalog: catalog).id)?.cycle ?? 0) }
        TabScreen {
            TabHeader(title: "Explore") {
                if !shoulderHUD {
                    Label("\(complete)", systemImage: "rosette")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .accessibilityLabel("\(complete) collections complete")
                }
            }

            AdaptivePair {
                FreePlayShelf()
            } trailing: {
                SectionTitle(text: "Worlds")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("explore-worlds-heading")
                // Scrolling the list is navigation: no haptic (see HAPTICS.md).
                LazyVGrid(columns: tileColumns(compact: 2, regular: 3, sizeClass: navigation.isSide ? .compact : sizeClass, typeSize: typeSize, spacing: 12),
                          alignment: .leading, spacing: 12) {
                    ForEach(catalog.regions) { region in
                        let packs = catalog.packs(in: region)
                        if !packs.isEmpty {
                            Section {
                                ForEach(packs) { pack in
                                    let active = store.activeWorldCollection(pack, catalog: catalog)
                                    PackCard(pack: active, solved: store.solvedLevels(in: active.id).count) { openPack = pack }
                                }
                            } header: {
                                RegionHeader(region: region,
                                             done: packs.filter { store.activeWorldCollection($0, catalog: catalog).id != $0.id }.count,
                                             total: packs.count)
                            }
                        }
                    }
                }
            }
        }
        .shoulderReadout(ShoulderReadout(text: "\(complete)", symbol: "rosette", label: "\(complete) collections complete"))
        .sheet(item: $openPack, onDismiss: {
            if let ref = selectedLevel {
                selectedLevel = nil
                play(.pack(ref))
            }
        }) { pack in
            PackSheet(pack: pack) { level in
                selectedLevel = level.ref
                openPack = nil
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

/// A pack as a postcard from where its puzzle was born: a cover in the pack's own colours with
/// the place's flag and a big puzzle glyph, then its name and progress. Deliberately unlike the
/// free play planets above and the daily tiles on Today, so a pack never reads as a puzzle type.
private struct PackCard: View {
    let pack: PuzzlePack
    let solved: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .title) private var coverHeight: CGFloat = 74

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }
    private var total: Int { pack.levels.count }
    private var done: Int { min(solved, total) }
    private var complete: Bool { done >= total }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                PackCover(pack: pack, complete: complete)
                    .frame(height: coverHeight)
                VStack(alignment: .leading, spacing: 4) {
                    Text(pack.name)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(2, reservesSpace: true)
                        .multilineTextAlignment(.leading)
                    Text(pack.origin)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                    if let cycle = WorldCollectionID.parse(pack.id)?.cycle {
                        Text("Collection \(cycle + 1)").font(.caption2.weight(.semibold)).foregroundStyle(kind.color)
                    }
                    HStack(spacing: 6) {
                        ProgressView(value: Double(done), total: Double(total))
                            .tint(kind.color)
                        Text("\(done)/\(total)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(kind.color.opacity(0.45)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(pack.name), \(pack.origin), \(complete ? "complete" : "\(solved) of \(total) levels solved")")
        .accessibilityIdentifier("pack-\(WorldCollectionID.parse(pack.id)?.baseID ?? pack.id)")
    }
}

/// A pack's cover art: a gradient of its puzzle colours, the flag (or globe) of where it comes
/// from, a large glyph of its first puzzle and a dot for each puzzle type inside.
struct PackCover: View {
    let pack: PuzzlePack
    var complete = false

    var body: some View {
        let kinds = pack.kinds.isEmpty ? [PuzzleKind.sudoku] : pack.kinds
        let colours = kinds.count > 1 ? kinds.prefix(3).map(\.color) : [kinds[0].secondaryColor, kinds[0].color]
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: colours.map { $0.opacity(0.85) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: kinds[0].symbol)
                    .font(.system(size: geo.size.height * 1.05, weight: .black))
                    .foregroundStyle(.white.opacity(0.22))
                    .rotationEffect(.degrees(-14))
                    .position(x: geo.size.width * 0.78, y: geo.size.height * 0.62)
                HStack(alignment: .top) {
                    Text(pack.emblem)
                        .font(.system(size: geo.size.height * 0.36))
                        .shadow(color: .black.opacity(0.35), radius: 2)
                    Spacer(minLength: 0)
                    if complete {
                        Image(systemName: "rosette")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(.black.opacity(0.3), in: Circle())
                    }
                }
                .padding(8)
                if kinds.count > 1 {
                    HStack(spacing: -5) {
                        ForEach(kinds.prefix(4), id: \.self) { k in PlanetDot(kind: k, size: 18) }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

extension PuzzlePack {
    /// The flag of the place the pack's story starts, read from its origin text (the earliest
    /// country it names), or a globe for its region when it names none.
    var emblem: String {
        let flags: [(String, String)] = [
            ("Switzerland", "🇨🇭"), ("Germany", "🇩🇪"), ("Greece", "🇬🇷"), ("France", "🇫🇷"),
            ("Belgium", "🇧🇪"), ("England", "🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}"),
            ("Poland", "🇵🇱"), ("China", "🇨🇳"), ("Japan", "🇯🇵"), ("Korea", "🇰🇷"), ("India", "🇮🇳"),
            ("Iraq", "🇮🇶"), ("Indonesia", "🇮🇩"), ("United States", "🇺🇸"),
        ]
        let found = flags.compactMap { name, flag in origin.range(of: name).map { ($0.lowerBound, flag) } }
            .min { $0.0 < $1.0 }
        if let found { return found.1 }
        switch regionID {
        case "africa", "europe": return "🌍"
        case "americas": return "🌎"
        case "world": return "🪐"
        default: return "🌏"
        }
    }
}

/// A pack's story and its levels. Levels open in order; solved ones stay replayable.
/// The story starts folded to a few lines so the level grid is on screen straight away.
struct PackSheet: View {
    let base: PuzzlePack
    let start: (PackLevel) -> Void
    @Environment(ProgressStore.self) private var store
    @State private var showWholeStory = false
    @State private var archiveCycle: Int?

    init(pack: PuzzlePack, start: @escaping (PackLevel) -> Void) {
        self.base = pack
        self.start = start
    }

    private var active: PuzzlePack { store.activeWorldCollection(base) }
    private var pack: PuzzlePack { archiveCycle.flatMap { PackCatalog.bundled.collection(baseID: base.id, cycle: $0) } ?? active }

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }

    var body: some View {
        let solved = store.solvedLevels(in: pack.id)
        let currentCycle = WorldCollectionID.parse(active.id)?.cycle ?? 0
        let shownCycle = WorldCollectionID.parse(pack.id)?.cycle ?? 0
        let mixed = Set(pack.levels.map(\.kind)).count > 1
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    PackCover(pack: pack, complete: solved.count >= pack.levels.count)
                        .frame(width: 64, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.name).font(.title2.bold())
                        Text("\(pack.origin) · \(pack.kinds.map(\.displayName).joined(separator: ", "))")
                            .font(.subheadline)
                            .foregroundStyle(kind.color)
                        HStack(spacing: 6) {
                            ProgressView(value: Double(min(solved.count, pack.levels.count)), total: Double(pack.levels.count))
                                .tint(kind.color)
                                .frame(maxWidth: 120)
                            Text("\(min(solved.count, pack.levels.count)) of \(pack.levels.count) solved")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(min(solved.count, pack.levels.count)) of \(pack.levels.count) levels solved")
                        .accessibilityIdentifier("pack-collection-progress")
                    }
                }
                .padding(.top, 24)
                .padding(.trailing, 36)

                if currentCycle > 0 {
                    Menu {
                        Button("Collection \(currentCycle + 1) · Current") { archiveCycle = nil }
                        ForEach((0..<currentCycle).reversed(), id: \.self) { cycle in
                            Button("Collection \(cycle + 1) · Complete") { archiveCycle = cycle }
                                .accessibilityIdentifier("pack-archive-\(cycle + 1)")
                        }
                    } label: {
                        Label("Collection \(shownCycle + 1)\(archiveCycle == nil ? " · Current" : " · Complete")", systemImage: "square.stack")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("pack-collection-menu")
                    .foregroundStyle(kind.color)
                }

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

                if let next = store.nextLevel(in: pack) {
                    let prior = store.hasStartedWorldLevel(next.ref) ? nil : store.prerequisite(for: next.kind, difficulty: next.difficulty)
                    if let prior {
                        Text("Solve \(prior.displayName) \(next.kind.displayName) to continue.")
                            .font(.caption).foregroundStyle(.white.opacity(0.75))
                    }
                    Button { start(next) } label: {
                        Label(prior == nil ? (solved.isEmpty ? "Start level 1" : "Play level \(next.number)") : "Unlock \(next.difficulty.displayName)", systemImage: prior == nil ? "play.fill" : "lock.fill")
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

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
                    ForEach(pack.levels) { level in
                        LevelTile(level: level, solved: solved.contains(level.ref.index),
                                  unlocked: store.isUnlocked(level.ref), forSale: false,
                                  freeTag: false,
                                  showsKind: mixed) { start(level) }
                    }
                }
                .padding(.top, 4)

            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
    }
}

/// One level of a pack: a big number in a tile whose look says where it stands. Solved levels
/// are filled in the pack's colour, the next one to play glows, levels not reached yet are dim,
/// and levels to buy show a lock. While a pack has levels to buy, its free opening is tagged.
private struct LevelTile: View {
    let level: PackLevel
    let solved: Bool
    /// Reached in order: the first level, solved ones and the one after each solved one.
    let progressUnlocked: Bool
    /// Past the free opening and not yet bought.
    let forSale: Bool
    let freeTag: Bool
    /// Mixed packs show each level's puzzle type.
    let showsKind: Bool
    let action: () -> Void

    init(level: PackLevel, solved: Bool, unlocked: Bool, forSale: Bool, freeTag: Bool, showsKind: Bool,
         action: @escaping () -> Void) {
        self.level = level
        self.solved = solved
        self.progressUnlocked = unlocked
        self.forSale = forSale
        self.freeTag = freeTag
        self.showsKind = showsKind
        self.action = action
    }

    private var unlocked: Bool { progressUnlocked && !forSale }
    private var isNext: Bool { unlocked && !solved }
    private var colour: Color { level.kind.color }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    if forSale {
                        Image(systemName: "lock.fill").font(.title3)
                            .foregroundStyle(progressUnlocked ? .orange : .white.opacity(0.7))
                    } else {
                        Text("\(level.number)")
                            .font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit())
                            .foregroundStyle(unlocked ? .white : .white.opacity(0.45))
                    }
                }
                .frame(height: 30)
                HStack(spacing: 3) {
                    if showsKind {
                        Image(systemName: level.kind.symbol).font(.caption2)
                    }
                    DifficultyBadge(difficulty: level.difficulty, color: solved ? .white : colour, showsLabel: false)
                        .scaleEffect(0.8)
                }
                .frame(height: 12)
                .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isNext ? colour : colour.opacity(unlocked ? 0.4 : 0.15), lineWidth: isNext ? 2 : 1)
            )
            .shadow(color: isNext ? colour.opacity(0.55) : .clear, radius: 6)
            .overlay(alignment: .topTrailing) {
                if solved {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.white, .green)
                        .padding(4)
                }
            }
            .overlay(alignment: .top) {
                if freeTag {
                    Text("FREE")
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(0.5)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.green.opacity(0.85), in: Capsule())
                        .foregroundStyle(.black)
                        .offset(y: -6)
                }
            }
            .opacity(unlocked || forSale ? 1 : 0.7)
        }
        .buttonStyle(PressableStyle())
        // Locked levels can't be pressed, so they deliberately make no haptic.
        .disabled(!unlocked)
        .accessibilityLabel("Level \(level.number), \(level.kind.displayName), \(level.difficulty.displayName)\(solved ? ", solved" : forSale ? ", unlock to play" : unlocked ? "" : ", locked")\(freeTag ? ", free" : "")")
        .accessibilityIdentifier("pack-level-\(level.number)")
    }

    private var background: Color {
        if solved { return colour.opacity(0.55) }
        if isNext { return colour.opacity(0.25) }
        return colour.opacity(forSale ? 0.04 : 0.08)
    }
}
