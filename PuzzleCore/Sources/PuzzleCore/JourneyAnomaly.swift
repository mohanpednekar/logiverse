import Foundation

/// One optional, separately seeded destination revealed by completing a map.
/// It is never a required landing site and does not inflate the parent workload.
public enum JourneyAnomaly {
    private static let prefix = Expedition.packPrefix + "anomaly."

    public static func isAnomaly(_ packID: String) -> Bool { packID.hasPrefix(prefix) }

    public static func pack(for id: ExpeditionCosmos.ID) -> PuzzlePack? {
        let map = ExpeditionCosmos(id: id)
        guard !map.kinds.isEmpty else { return nil }
        let mapKey = map.packID(for: .sudoku)
        var rng = SeededRandom(seed: Seeds.combine(0x414E_4F4D_414C_5901, Seeds.code(for: mapKey)))
        let kind = map.kinds[rng.int(below: map.kinds.count)]
        let base = map.packID(for: kind)
        let packID = prefix + String(base.dropFirst(Expedition.packPrefix.count))
        let level = PackLevel(ref: .init(packID: packID, index: 0), kind: kind, difficulty: .expert,
                              seed: Seeds.combine(0x414E_4F4D_414C_5901, Seeds.code(for: packID)), size: nil)
        return .init(id: packID, name: "Anomaly", regionID: "expedition-anomaly",
                     origin: map.system(of: kind)?.name ?? "Cosmos",
                     blurb: kind.tagline, stages: [.init(kind: kind, difficulty: .expert, count: 1, size: nil)],
                     levels: [level])
    }

    public static func mapID(of packID: String) -> ExpeditionCosmos.ID? {
        guard isAnomaly(packID),
              let parsed = ExpeditionCosmos.ID.parse(packID: Expedition.packPrefix + String(packID.dropFirst(prefix.count))),
              pack(for: parsed.id)?.id == packID else { return nil }
        return parsed.id
    }

    public static func pack(id: String) -> PuzzlePack? {
        mapID(of: id).flatMap { pack(for: $0) }
    }
}
