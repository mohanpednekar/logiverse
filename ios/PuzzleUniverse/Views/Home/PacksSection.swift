import PuzzleCore
import SwiftUI

/// "Puzzles of the World" on the home screen: every pack from the bundled catalog,
/// grouped by region. The section is driven entirely by `PackCatalog`, so a new pack in
/// packs.json shows up here with no view changes.
struct PacksSection: View {
    @Environment(ProgressStore.self) private var store
    var catalog: PackCatalog = .bundled
    let open: (PuzzlePack) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Puzzles of the World")
                    .font(.title2.bold())
                Text("Packs of hand-picked levels, each with the story of where its puzzle comes from.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
            }
            ForEach(catalog.regions) { region in
                VStack(alignment: .leading, spacing: 8) {
                    Text(region.name.uppercased())
                        .font(.caption.weight(.semibold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.5))
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(catalog.packs(in: region)) { pack in
                                PackCard(pack: pack, solved: store.solvedLevels(in: pack.id).count) { open(pack) }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .scrollIndicators(.hidden)
                }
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
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: -10) {
                    ForEach(pack.kinds.prefix(4), id: \.self) { k in PlanetBadge(kind: k, size: 30) }
                }
                Text(pack.name)
                    .font(.headline)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text(pack.origin)
                    .font(.caption)
                    .foregroundStyle(kind.color)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    ProgressView(value: Double(min(solved, pack.levels.count)), total: Double(pack.levels.count))
                        .tint(kind.color)
                    Image(systemName: complete ? "rosette" : "flag.checkered")
                        .font(.caption)
                        .foregroundStyle(complete ? kind.color : .white.opacity(0.5))
                }
                Text(complete ? "Complete" : "\(solved) of \(pack.levels.count) levels")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(14)
            .frame(width: 176, alignment: .leading)
            .background(
                LinearGradient(colors: [kind.color.opacity(0.22), kind.color.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(kind.color.opacity(0.35)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(pack.name), \(pack.origin), \(complete ? "complete" : "\(solved) of \(pack.levels.count) levels solved")")
        .accessibilityIdentifier("pack-\(pack.id)")
    }
}

/// A pack's story and its levels. Levels open in order; solved ones stay replayable.
struct PackSheet: View {
    let pack: PuzzlePack
    let start: (PackLevel) -> Void
    @Environment(ProgressStore.self) private var store

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }

    var body: some View {
        let solved = store.solvedLevels(in: pack.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    PlanetBadge(kind: kind, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.name).font(.title2.bold())
                        Text(pack.origin).font(.subheadline).foregroundStyle(kind.color)
                    }
                }
                .padding(.top, 24)

                Text(pack.blurb)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                Text(pack.kinds.map(\.displayName).joined(separator: " · "))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))

                if let next = store.nextLevel(in: pack) {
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
                                  unlocked: store.isUnlocked(level.ref)) { start(level) }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }
}

private struct LevelTile: View {
    let level: PackLevel
    let solved: Bool
    let unlocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if unlocked {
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
            .padding(.vertical, 10)
            .background(level.kind.color.opacity(unlocked ? 0.16 : 0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(level.kind.color.opacity(unlocked ? 0.4 : 0.15)))
            .opacity(unlocked ? 1 : 0.55)
        }
        .buttonStyle(PressableStyle())
        // Locked levels can't be pressed, so they deliberately make no haptic.
        .disabled(!unlocked)
        .accessibilityLabel("Level \(level.number), \(level.kind.displayName), \(level.difficulty.displayName)\(solved ? ", solved" : unlocked ? "" : ", locked")")
        .accessibilityIdentifier("pack-level-\(level.number)")
    }
}
