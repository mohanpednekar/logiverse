import Foundation

/// Version 3 defines a Cosmos as a bounded tree of clusters and galaxies. Each galaxy
/// is a map of systems and puzzle planets; its seeded packs remain independently addressable.
/// No date or random state is consulted when reopening an existing Cosmos.
public struct JourneyTopology: Sendable, Hashable {
    public struct Galaxy: Sendable, Hashable, Identifiable {
        public let index: Int
        public let clusterIndex: Int
        public let name: String
        public var id: Int { index }
    }

    public struct Cluster: Sendable, Hashable, Identifiable {
        public let index: Int
        public let name: String
        public let galaxies: [Galaxy]
        public var id: Int { index }
    }

    public let started: Int64
    public let clusters: [Cluster]
    public var galaxies: [Galaxy] { clusters.flatMap(\.galaxies) }

    public init(started: Int64) {
        self.started = started
        var rng = SeededRandom(seed: Seeds.combine(0x4A4F_5552_4E45_5903, UInt64(bitPattern: started)))
        let names = rng.shuffled(["Asterion", "Cygnus", "Lyra", "Vela", "Phoenix", "Carina"])
        let clusterNames = rng.shuffled(["Aurora", "Horizon", "Celestia", "Solstice"])
        var index = 0
        var result: [Cluster] = []
        // Four to six galaxies at four to six hours of weighted work each. This is
        // roughly two to three months at twenty minutes of play per day, not a lock.
        for cluster in 0..<2 {
            var children: [Galaxy] = []
            for _ in 0..<(2 + rng.int(below: 2)) {
                children.append(.init(index: index, clusterIndex: cluster, name: names[index]))
                index += 1
            }
            result.append(.init(index: cluster, name: clusterNames[cluster], galaxies: children))
        }
        clusters = result
    }

    public func galaxy(_ index: Int) -> Galaxy? { galaxies.first { $0.index == index } }

    public func mapID(_ index: Int) -> ExpeditionCosmos.ID? {
        guard (0...253_402_300_799).contains(started), galaxy(index) != nil else { return nil }
        return .journeyV3(started: started, galaxy: index)
    }

    public func isComplete(solved: (String) -> Set<Int>) -> Bool {
        galaxies.allSatisfy { region in
            guard let id = mapID(region.index) else { return false }
            return ExpeditionCosmos(id: id).isComplete(solved: solved)
        }
    }
}

/// The name of the single journey tab derives from actual exploration, never elapsed days
/// or the map currently being browsed. Raw values are intentionally ordered by scope.
public enum JourneyChapter: Int, Sendable, Comparable, CaseIterable {
    case inception, probe, expedition, traverse, voyage, odyssey
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    public var title: String {
        switch self {
        case .inception: "Inception"
        case .probe: "Probe"
        case .expedition: "Expedition"
        case .traverse: "Traverse"
        case .voyage: "Voyage"
        case .odyssey: "Odyssey"
        }
    }
}
