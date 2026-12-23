import Foundation

// Puzzle packs: hand-ordered runs of levels grouped by where a puzzle comes from.
//
// Packs are data, not code. They live in `Resources/packs.json`, and adding a pack (or a
// pack for a new puzzle type, once that type's engine exists) needs no code change here.
// Each level is a fixed (kind, difficulty, seed), so a pack is the same for every player
// and every platform, and every level goes through `PuzzleGenerator`, which only returns
// puzzles that passed `PuzzleValidator`.

/// A cultural or geographic grouping of packs, shown as a section in the app.
public struct PackRegion: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
}

/// Identifies one level of one pack. Stored in saved games, so keep it small and stable.
public struct PackLevelRef: Codable, Hashable, Sendable {
    public let packID: String
    public let index: Int

    public init(packID: String, index: Int) {
        self.packID = packID
        self.index = index
    }
}

/// One playable level: everything needed to generate its puzzle.
public struct PackLevel: Hashable, Sendable, Identifiable {
    public let ref: PackLevelRef
    public let kind: PuzzleKind
    public let difficulty: Difficulty
    public let seed: UInt64
    /// A grid size other than the difficulty's usual one, e.g. 5×5 magic squares.
    public let size: Int?

    public var id: String { "\(ref.packID)#\(ref.index)" }
    /// 1-based, for display.
    public var number: Int { ref.index + 1 }

    public func puzzle() -> Puzzle {
        // Weekly Cosmoi have a frozen recipe, including their puzzle generator version.
        let version: Int
        if WorldCollectionID.parse(ref.packID) != nil {
            version = 1
        } else if case .weeklyV1(_)? = ExpeditionCosmos.ID.parse(packID: ref.packID)?.id {
            version = 1
        } else {
            version = PuzzleGenerator.currentVersion
        }
        return PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: seed, size: size, version: version)
    }
}

public struct PuzzlePack: Hashable, Sendable, Identifiable {
    /// A run of levels at one difficulty: the pack's difficulty curve is its list of stages.
    public struct Stage: Hashable, Sendable {
        public let kind: PuzzleKind
        public let difficulty: Difficulty
        public let count: Int
        /// Optional grid size override (see `PuzzleGenerator.supportedSizes`).
        public let size: Int?
    }

    /// Stable identifier, used in save data and level seeds. Never rename a shipped pack.
    public let id: String
    public let name: String
    public let regionID: String
    /// Where the puzzle comes from, e.g. "China" or "Switzerland and Korea".
    public let origin: String
    /// A short note on the puzzle's history, shown when the pack opens.
    public let blurb: String
    public let stages: [Stage]
    public let levels: [PackLevel]

    /// The puzzle types in this pack, in order of first appearance.
    public var kinds: [PuzzleKind] {
        var seen: [PuzzleKind] = []
        for stage in stages where !seen.contains(stage.kind) { seen.append(stage.kind) }
        return seen
    }

    public func level(_ index: Int) -> PackLevel? {
        levels.indices.contains(index) ? levels[index] : nil
    }
}

/// A saved ID for a generated collection. The original collection keeps its historic ID.
public struct WorldCollectionID: Hashable, Sendable {
    public let baseID: String
    public let cycle: Int
    public var packID: String { cycle == 0 ? baseID : "world-v1/\(baseID)/\(cycle)" }
    public static func parse(_ id: String) -> Self? {
        let parts = id.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "world-v1", !parts[1].isEmpty,
              let cycle = Int(parts[2]), cycle > 0, cycle < Int.max,
              String(cycle) == parts[2] else { return nil }
        return Self(baseID: String(parts[1]), cycle: cycle)
    }
}

public struct PackCatalog: Sendable {
    public let regions: [PackRegion]
    public let packs: [PuzzlePack]

    public func pack(id: String) -> PuzzlePack? {
        if let base = packs.first(where: { $0.id == id }) { return base }
        guard let identity = WorldCollectionID.parse(id) else { return nil }
        return collection(baseID: identity.baseID, cycle: identity.cycle)
    }

    /// Cycle zero is exactly the shipped curated pack. Later cycles have immutable IDs,
    /// v1 generator and the existing theme, difficulty curve and grid sizes.
    public func collection(baseID: String, cycle: Int) -> PuzzlePack? {
        guard cycle >= 0, cycle < Int.max,
              let base = packs.first(where: { $0.id == baseID }) else { return nil }
        if cycle == 0 { return base }
        let id = WorldCollectionID(baseID: baseID, cycle: cycle).packID
        let levels = base.levels.map { level in
            PackLevel(ref: PackLevelRef(packID: id, index: level.ref.index),
                      kind: level.kind, difficulty: level.difficulty,
                      seed: Seeds.combine(Seeds.code(for: id), UInt64(level.ref.index)),
                      size: level.size)
        }
        return PuzzlePack(id: id, name: base.name, regionID: base.regionID, origin: base.origin,
                          blurb: base.blurb, stages: base.stages, levels: levels)
    }

    /// The first incomplete collection is the only active one. Earlier cycles are archives.
    public func activeCollection(baseID: String, solved: (String) -> Set<Int>) -> PuzzlePack? {
        guard let base = collection(baseID: baseID, cycle: 0) else { return nil }
        let required = Set(base.levels.map(\.ref.index))
        var cycle = 0
        while cycle < Int.max - 1 {
            let id = WorldCollectionID(baseID: baseID, cycle: cycle).packID
            if !solved(id).isSuperset(of: required) { break }
            cycle += 1
        }
        return collection(baseID: baseID, cycle: cycle)
    }

    public func level(_ ref: PackLevelRef) -> PackLevel? { pack(id: ref.packID)?.level(ref.index) }

    public func packs(in region: PackRegion) -> [PuzzlePack] { packs.filter { $0.regionID == region.id } }

    /// The bundled catalog. Loading never fails at runtime: a broken file yields an empty
    /// catalog, and `PackTests` makes sure the shipped file is never broken.
    public static let bundled: PackCatalog = {
        guard let url = Bundle.module.url(forResource: "packs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? decode(data)
        else { return PackCatalog(regions: [], packs: []) }
        return catalog
    }()

    public enum LoadError: Error, Equatable {
        case unsupportedVersion(Int)
        case duplicatePack(String)
        case unknownRegion(pack: String, region: String)
        case emptyPack(String)
        case seedCountMismatch(String)
        case unsupportedSize(pack: String, size: Int)
    }

    /// Decodes a catalog. Packs that need a puzzle type this build doesn't know are skipped,
    /// so a newer catalog still loads in an older app.
    public static func decode(_ data: Data) throws -> PackCatalog {
        let file = try JSONDecoder().decode(File.self, from: data)
        guard file.version == 1 else { throw LoadError.unsupportedVersion(file.version) }
        let regionIDs = Set(file.regions.map(\.id))
        var ids = Set<String>()
        var packs: [PuzzlePack] = []
        for raw in file.packs {
            guard ids.insert(raw.id).inserted else { throw LoadError.duplicatePack(raw.id) }
            guard regionIDs.contains(raw.region) else { throw LoadError.unknownRegion(pack: raw.id, region: raw.region) }
            var stages: [PuzzlePack.Stage] = []
            var supported = true
            for stage in raw.curve {
                guard let kind = PuzzleKind(rawValue: stage.kind ?? raw.kind ?? "") else {
                    supported = false
                    break
                }
                if let size = stage.size, !PuzzleGenerator.supportedSizes(kind).contains(size) {
                    throw LoadError.unsupportedSize(pack: raw.id, size: size)
                }
                stages.append(.init(kind: kind, difficulty: stage.difficulty, count: stage.count, size: stage.size))
            }
            guard supported else { continue }
            let total = stages.reduce(0) { $0 + $1.count }
            guard total > 0, stages.allSatisfy({ $0.count > 0 }) else { throw LoadError.emptyPack(raw.id) }
            if let seeds = raw.seeds, seeds.count != total { throw LoadError.seedCountMismatch(raw.id) }

            var levels: [PackLevel] = []
            for stage in stages {
                for _ in 0..<stage.count {
                    let index = levels.count
                    let seed = raw.seeds?[index] ?? Seeds.combine(Seeds.code(for: raw.id), UInt64(index))
                    levels.append(PackLevel(ref: PackLevelRef(packID: raw.id, index: index),
                                            kind: stage.kind, difficulty: stage.difficulty, seed: seed, size: stage.size))
                }
            }
            packs.append(PuzzlePack(id: raw.id, name: raw.name, regionID: raw.region, origin: raw.origin,
                                    blurb: raw.blurb, stages: stages, levels: levels))
        }
        let usedRegions = Set(packs.map(\.regionID))
        return PackCatalog(regions: file.regions.filter { usedRegions.contains($0.id) }, packs: packs)
    }

    // The on-disk format. See "about" at the top of packs.json.
    private struct File: Decodable {
        let version: Int
        let regions: [PackRegion]
        let packs: [RawPack]
    }

    private struct RawPack: Decodable {
        let id: String
        let name: String
        let region: String
        let origin: String
        let blurb: String
        /// Default puzzle type for every stage.
        let kind: String?
        let curve: [RawStage]
        /// Optional fixed seeds, one per level, to pin specific puzzles.
        let seeds: [UInt64]?
    }

    private struct RawStage: Decodable {
        let kind: String?
        let difficulty: Difficulty
        let count: Int
        let size: Int?
    }
}

extension Seeds {
    /// Stable code for any text (FNV-1a), independent of Swift's hashing.
    public static func code(for text: String) -> UInt64 {
        text.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
    }
}
