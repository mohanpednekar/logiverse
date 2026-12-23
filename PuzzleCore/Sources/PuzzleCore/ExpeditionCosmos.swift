import Foundation

/// A generated Expedition Cosmos. Its weekly identity and v1 recipe are frozen so a saved
/// landing site never changes when another week begins or a new puzzle type is added.
public struct ExpeditionCosmos: Sendable, Hashable {
    public enum ID: Codable, Hashable, Sendable {
        case curated
        case weeklyV1(monday: DayKey)

        /// Shares the dailies' Gregorian civil day, not a locale-dependent week number.
        public static func weekly(containing day: DayKey) -> ID {
            .weeklyV1(monday: day.offset(by: 1 - day.isoWeekday))
        }

        public var monday: DayKey? {
            if case .weeklyV1(let monday) = self { return monday }
            return nil
        }

        public func packID(for kind: PuzzleKind) -> String {
            switch self {
            case .curated: return Expedition.packPrefix + kind.rawValue
            case .weeklyV1(let monday):
                return Expedition.packPrefix + "w1.\(monday.dayNumber).\(kind.rawValue)"
            }
        }

        /// Decode both original pack IDs and generated pack IDs. Reject unknown recipe versions
        /// and malformed or non-Monday identities rather than treating them as curated worlds.
        public static func parse(packID: String) -> (id: ID, kind: PuzzleKind)? {
            guard packID.hasPrefix(Expedition.packPrefix) else { return nil }
            let tail = String(packID.dropFirst(Expedition.packPrefix.count))
            if let kind = PuzzleKind(rawValue: tail) { return (.curated, kind) }
            let parts = tail.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 3, parts[0] == "w1",
                  let number = Int(parts[1]), (0...3_000_000).contains(number),
                  String(number) == parts[1], let kind = PuzzleKind(rawValue: String(parts[2])),
                  ExpeditionCosmos.v1Kinds.contains(kind) else { return nil }
            let monday = DayKey(dayNumber: number)
            guard monday.isoWeekday == 1 else { return nil }
            return (.weeklyV1(monday: monday), kind)
        }
    }

    private static let v1Systems: [Expedition.StarSystem] = [
        .init(id: "lumen", name: "Lumen", blurb: "Number grids, where every digit has its place.",
              kinds: [.sudoku, .latinSquare, .futoshiki, .magicSquare, .kropki], center: .init(x: 310, y: 1680)),
        .init(id: "vesper", name: "Vesper", blurb: "A new constellation of puzzles.",
              kinds: [.takuzu, .nonogram, .lightUp, .loneNumbers, .queens], center: .init(x: 690, y: 1320)),
        .init(id: "halcyon", name: "Halcyon", blurb: "A new constellation of puzzles.",
              kinds: [.jigsawSudoku, .sumCages, .cageMath, .skyscrapers, .mapColouring], center: .init(x: 310, y: 960)),
        .init(id: "orrery", name: "Orrery", blurb: "A new constellation of puzzles.",
              kinds: [.maze, .knightsTour, .shapeFit], center: .init(x: 690, y: 600)),
        .init(id: "far-reach", name: "Far Reach", blurb: "A new constellation of puzzles.",
              kinds: [.pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs], center: .init(x: 330, y: 240)),
    ]
    private static let v1Kinds = v1Systems.flatMap(\.kinds)
    private static let v1Difficulties: [Difficulty] = [.easy, .easy, .medium, .medium, .hard]

    public let id: ID
    public let systems: [Expedition.StarSystem]
    private let mirrored: Bool

    public init(id: ID) {
        self.id = id
        switch id {
        case .curated:
            systems = Expedition.systems
            mirrored = false
        case .weeklyV1(let monday):
            // Keep the original free puzzle types free and paid puzzle types paid. V1 uses
            // exactly the original system capacities and safe map geometry.
            var rng = SeededRandom(seed: Seeds.combine(0x434F_534D_4F53_0001,
                                                       UInt64(bitPattern: Int64(monday.dayNumber))))
            let free = rng.shuffled(Self.v1Systems[0].kinds)
            let paid = rng.shuffled(Self.v1Systems.dropFirst().flatMap(\.kinds))
            let mirror = (monday.dayNumber / 7).isMultiple(of: 2)
            mirrored = mirror
            var offset = 0
            systems = Self.v1Systems.enumerated().map { index, template in
                let n = template.kinds.count
                let kinds = index == 0 ? free : Array(paid[offset..<(offset+n)])
                if index != 0 { offset += n }
                let center = Expedition.MapPoint(x: mirror ? 1000 - template.center.x : template.center.x,
                                                 y: template.center.y)
                return .init(id: template.id, name: template.name, blurb: template.blurb,
                             kinds: kinds, center: center)
            }
        }
    }

    public var kinds: [PuzzleKind] { systems.flatMap(\.kinds) }
    public var siteDifficulties: [Difficulty] {
        id == .curated ? Expedition.siteDifficulties : Self.v1Difficulties
    }
    public var totalSites: Int { kinds.count * siteDifficulties.count }

    public func systemIndex(of kind: PuzzleKind) -> Int? {
        systems.firstIndex { $0.kinds.contains(kind) }
    }

    public func system(of kind: PuzzleKind) -> Expedition.StarSystem? {
        systemIndex(of: kind).map { systems[$0] }
    }

    public func position(of kind: PuzzleKind) -> Expedition.MapPoint {
        if id == .curated { return Expedition.position(of: kind) }
        guard let index = systemIndex(of: kind), let slot = systems[index].kinds.firstIndex(of: kind) else {
            return .init(x: 500, y: 960)
        }
        let system = systems[index]
        let turn = index.isMultiple(of: 2) ? 1.0 : -1.0
        let angle = (-90.0 + 30.0 * turn + 360.0 / Double(system.kinds.count) * Double(slot)) * .pi / 180
        let radius = 165.0 + (slot.isMultiple(of: 2) ? 0 : 28)
        return .init(x: system.center.x + (mirrored ? -1 : 1) * radius * cos(angle),
                     y: system.center.y + radius * sin(angle))
    }

    public func packID(for kind: PuzzleKind) -> String { id.packID(for: kind) }

    public func pack(for kind: PuzzleKind) -> PuzzlePack? {
        if id == .curated { return Expedition.pack(for: kind) }
        guard let system = system(of: kind), let index = systemIndex(of: kind) else { return nil }
        let packID = id.packID(for: kind)
        let levels = siteDifficulties.enumerated().map { site, difficulty in
            PackLevel(ref: .init(packID: packID, index: site), kind: kind, difficulty: difficulty,
                      seed: Seeds.combine(Seeds.code(for: packID), UInt64(site)), size: nil)
        }
        let stages: [PuzzlePack.Stage] = [
            .init(kind: kind, difficulty: .easy, count: 2, size: nil),
            .init(kind: kind, difficulty: .medium, count: 2, size: nil),
            .init(kind: kind, difficulty: .hard, count: 1, size: nil),
        ]
        return .init(id: packID, name: kind.displayName, regionID: "expedition-\(index)",
                     origin: "\(system.name) system", blurb: kind.tagline, stages: stages, levels: levels)
    }

    public func sitesSolved(inSystem index: Int, solved: (String) -> Set<Int>) -> Int {
        guard systems.indices.contains(index) else { return 0 }
        return systems[index].kinds.reduce(0) { total, kind in
            total + solved(packID(for: kind)).filter { siteDifficulties.indices.contains($0) }.count
        }
    }

    public func sitesSolved(solved: (String) -> Set<Int>) -> Int {
        systems.indices.reduce(0) { $0 + sitesSolved(inSystem: $1, solved: solved) }
    }

    public func isComplete(solved: (String) -> Set<Int>) -> Bool {
        sitesSolved(solved: solved) == totalSites
    }

    public func openSystems(solved: (String) -> Set<Int>) -> Int {
        var open = 1
        let threshold = id == .curated ? Expedition.sitesToChartNextSystem : 3
        while open < systems.count, sitesSolved(inSystem: open - 1, solved: solved) >= threshold { open += 1 }
        return open
    }

    public func isOpen(_ kind: PuzzleKind, solved: (String) -> Set<Int>) -> Bool {
        guard let index = systemIndex(of: kind) else { return false }
        return index < openSystems(solved: solved)
    }

    public func isOpen(_ ref: PackLevelRef, solved: (String) -> Set<Int>) -> Bool {
        guard let parsed = ID.parse(packID: ref.packID), parsed.id == id,
              siteDifficulties.indices.contains(ref.index), isOpen(parsed.kind, solved: solved) else { return false }
        let done = solved(ref.packID)
        return ref.index == 0 || done.contains(ref.index) || done.contains(ref.index - 1)
    }

    public func suggestedPlanet(solved: (String) -> Set<Int>,
                                canEnter: (Expedition.StarSystem) -> Bool = { _ in true }) -> PuzzleKind {
        let reachable = systems.prefix(openSystems(solved: solved)).filter(canEnter).flatMap(\.kinds)
        return reachable.first { kind in
            !Set(siteDifficulties.indices).isSubset(of: solved(packID(for: kind)))
        } ?? reachable.last ?? .sudoku
    }
}

/// Only activated weekly identities need persisting. The old pack progress remains the source
/// of truth for completion; all identities before the current one are completed.
public struct ExpeditionCosmosHistory: Codable, Hashable, Sendable {
    public private(set) var activated: [ExpeditionCosmos.ID] = []

    public init() {}

    public var current: ExpeditionCosmos.ID { activated.last ?? .curated }

    public var completed: [ExpeditionCosmos.ID] {
        guard !activated.isEmpty else { return [] }
        return [.curated] + Array(activated.dropLast())
    }

    /// A missed week doesn't create a backlog, and clock rollback can't unlock an older Cosmos.
    /// Returns the identity newly activated, or nil if completion/week eligibility is not met.
    @discardableResult
    public mutating func advanceIfEligible(today: DayKey, solved: (String) -> Set<Int>) -> ExpeditionCosmos.ID? {
        guard ExpeditionCosmos(id: current).isComplete(solved: solved) else { return nil }
        let next = ExpeditionCosmos.ID.weekly(containing: today)
        if let last = current.monday, let monday = next.monday, monday <= last { return nil }
        activated.append(next)
        return next
    }
}
