import Foundation

/// An earned permanent collectible, not a currency. Stable IDs are namespaced by
/// actual generated map and landing-site identity; a replay never produces a new grant.
public struct JourneyHonor: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case relicFragment, relic, boardSkin, chartFragment, badge, galaxyTheme
        case hiddenDestination, animatedTheme, cosmicTitle, cosmosTrophy, prestigeHonor
        case exclusiveSet

        public var rarity: Int {
            switch self {
            case .relicFragment: 0
            case .relic, .boardSkin: 1
            case .chartFragment, .badge: 2
            case .galaxyTheme, .hiddenDestination: 3
            case .animatedTheme, .cosmicTitle: 4
            case .cosmosTrophy: 5
            case .prestigeHonor, .exclusiveSet: 6
            }
        }
    }
    public let id: String
    public let kind: Kind
    public let name: String
    public let origin: String

    /// Stable visual palette component, never dependent on Swift randomized hashing.
    public var cosmeticHue: Double {
        let hash = id.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Double(hash % 360) / 360
    }

    public init(id: String, kind: Kind, name: String, origin: String) {
        self.id = id
        self.kind = kind
        self.name = name
        self.origin = origin
    }
}

public enum JourneyHonors {
    private static func honor(_ kind: JourneyHonor.Kind, _ scope: String, _ name: String, _ origin: String) -> JourneyHonor {
        JourneyHonor(id: "honor.v1.\(kind.rawValue).\(scope)", kind: kind, name: name, origin: origin)
    }

    /// Only activated maps can grant honors. Bounds-checked, contiguous site progress
    /// determines every reward. The legacy map and pack IDs are never rewritten.
    public static func earned(history: ExpeditionCosmosHistory, solved: (String) -> Set<Int>) -> Set<JourneyHonor> {
        let ids: [ExpeditionCosmos.ID] = [.curated] + history.activated
        let admitted = Set(ids)
        var result = Set<JourneyHonor>()
        var starts = Set<Int64>()
        func completed(_ map: ExpeditionCosmos, _ kind: PuzzleKind) -> Bool {
            Set(map.siteDifficulties(for: kind).indices).isSubset(of: solved(map.packID(for: kind)))
        }
        for id in ids {
            let map = ExpeditionCosmos(id: id)
            guard !map.kinds.isEmpty else { continue }
            let mapKey = map.packID(for: .sudoku)
            let mapName: String
            if case .journeyV3(let started, let galaxy) = id,
               let region = JourneyTopology(started: started).galaxy(galaxy) {
                starts.insert(started)
                mapName = region.name
            } else {
                mapName = id == .curated ? "Original Cosmos" : "Voyage"
            }
            for system in map.systems {
                for kind in system.kinds {
                    let pack = map.packID(for: kind)
                    let progress = solved(pack)
                    for site in map.siteDifficulties(for: kind).indices.prefix(while: { progress.contains($0) }) {
                        result.insert(honor(.relicFragment, "\(pack).\(site)", "Fragment \(site + 1)", kind.displayName))
                    }
                    if completed(map, kind) {
                        result.insert(honor(.relic, pack, "\(kind.displayName) Relic", mapName))
                        result.insert(honor(.boardSkin, pack, "\(kind.displayName) Skin", mapName))
                    }
                }
                if system.kinds.allSatisfy({ completed(map, $0) }) {
                    result.insert(honor(.chartFragment, "\(mapKey).\(system.id)", "\(system.name) Chart", mapName))
                    result.insert(honor(.badge, "\(mapKey).\(system.id)", "\(system.name) Honor", mapName))
                }
            }
            if map.isComplete(solved: solved) {
                result.insert(honor(.galaxyTheme, mapKey, "\(mapName) Sky", mapName))
                result.insert(honor(.hiddenDestination, mapKey, "\(mapName) Anomaly", mapName))
                if case .journeyV3 = id {} else {
                    result.insert(honor(.cosmosTrophy, mapKey, "\(mapName) Trophy", mapName))
                }
            }
        }
        var completeRoots = 0
        for started in starts.sorted() {
            let cosmos = JourneyTopology(started: started)
            let key = "cosmos.\(started)"
            for cluster in cosmos.clusters {
                guard cluster.galaxies.allSatisfy({ galaxy in
                    guard let id = cosmos.mapID(galaxy.index), admitted.contains(id) else { return false }
                    return ExpeditionCosmos(id: id).isComplete(solved: solved)
                }) else { continue }
                let scope = "\(key).cluster.\(cluster.index)"
                result.insert(honor(.animatedTheme, scope, "\(cluster.name) Aurora", cluster.name))
                result.insert(honor(.cosmicTitle, scope, "\(cluster.name) Voyager", cluster.name))
            }
            guard cosmos.galaxies.allSatisfy({ galaxy in
                cosmos.mapID(galaxy.index).map { admitted.contains($0) } ?? false
            }), cosmos.isComplete(solved: solved) else { continue }
            completeRoots += 1
            result.insert(honor(.cosmosTrophy, key, "Cosmos Trophy", cosmos.clusters.first?.name ?? "Cosmos"))
            if completeRoots >= 2 {
                result.insert(honor(.prestigeHonor, key, "Multiverse Pioneer", "Odyssey"))
                result.insert(honor(.exclusiveSet, key, "Odyssey Regalia", "Odyssey"))
            }
        }
        return result
    }
}
