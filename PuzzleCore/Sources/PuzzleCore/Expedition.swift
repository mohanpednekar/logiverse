import Foundation

// Expedition: the puzzle planets laid out as a map of star systems that the player crosses.
//
// Every puzzle type is already a planet (Explore, Profile). Expedition puts those planets in
// five star systems on one map. Each planet has a short run of landing sites, which are
// ordinary seeded levels (`PackLevel`s in a `PuzzlePack` whose id starts with
// `Expedition.packPrefix`), so they save, resume, unlock in order and stay the same forever
// exactly like pack levels. The first system is free; the others are in Logiverse Odyssey, a
// one-time purchase (`StoreRules.freeSystems`, `AccessPolicy.access(to:)`). Inside a system the
// only paid gate on a site is the one every puzzle has, its difficulty.
//
// The route: the first system is open from the start. Landing on enough sites in a system
// charts the jump to the next one. Inside an open system, every planet's first site is open
// and each solved site opens the one after it. The route is the same whatever a player owns:
// Odyssey lets them into a system, it doesn't skip the way there.
//
// The layout is platform-neutral (map units, not points), so the Android port draws the
// same cosmos.

public enum Expedition {
    /// Where something sits on the map, in map units (see `mapWidth` and `mapHeight`).
    /// The first system is at the bottom; the route climbs.
    public struct MapPoint: Hashable, Sendable {
        public let x: Double
        public let y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// A star and the planets that orbit it.
    public struct StarSystem: Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// One line on what the system's planets have in common.
        public let blurb: String
        public let kinds: [PuzzleKind]
        public let center: MapPoint
        public var starCount: Int = 1
    }

    public static let mapWidth = 1000.0
    public static let mapHeight = 1920.0
    /// How far planets orbit from their star, in map units (alternate planets sit a little
    /// further out, so labels don't line up).
    public static let orbitRadius = 165.0

    /// Pack ids for expedition planets start with this. Never change it: it is in save data.
    public static let packPrefix = "expedition."

    /// Each planet's landing sites, in order. Seeds come from the pack id and the index, so
    /// never reorder or shorten this; new sites may only be added at the end.
    public static let siteDifficulties: [Difficulty] = [.easy, .easy, .medium, .medium, .hard]

    /// Sites to land on in a system before the jump to the next one opens.
    public static let sitesToChartNextSystem = 3

    /// The five systems, in route order. Every puzzle type sits in exactly one
    /// (`ExpeditionTests` checks this, so a new type must be given a home).
    public static let systems: [StarSystem] = [
        StarSystem(id: "lumen", name: "Lumen", blurb: "Number grids, where every digit has its place.",
                   kinds: [.sudoku, .latinSquare, .futoshiki, .magicSquare, .kropki],
                   center: MapPoint(x: 310, y: 1680)),
        StarSystem(id: "vesper", name: "Vesper", blurb: "Light and shade: fill, mark and balance the board.",
                   kinds: [.takuzu, .nonogram, .lightUp, .loneNumbers, .queens],
                   center: MapPoint(x: 690, y: 1320)),
        StarSystem(id: "halcyon", name: "Halcyon", blurb: "Cages, regions and skylines.",
                   kinds: [.jigsawSudoku, .sumCages, .cageMath, .skyscrapers, .mapColouring],
                   center: MapPoint(x: 310, y: 960)),
        StarSystem(id: "orrery", name: "Orrery", blurb: "Paths and pieces: tours, mazes and outlines.",
                   kinds: [.maze, .knightsTour, .shapeFit],
                   center: MapPoint(x: 690, y: 600)),
        StarSystem(id: "far-reach", name: "Far Reach", blurb: "Moves to plan: jump, sow, stack and pour.",
                   kinds: [.pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs],
                   center: MapPoint(x: 330, y: 240)),
    ]

    /// Every planet on the route, in order.
    public static var kinds: [PuzzleKind] { systems.flatMap(\.kinds) }

    public static var totalSites: Int { kinds.count * siteDifficulties.count }

    public static func systemIndex(of kind: PuzzleKind) -> Int? {
        systems.firstIndex { $0.kinds.contains(kind) }
    }

    public static func system(of kind: PuzzleKind) -> StarSystem? {
        systemIndex(of: kind).map { systems[$0] }
    }

    /// Where a planet sits: on an orbit around its system's star, spread evenly.
    public static func position(of kind: PuzzleKind) -> MapPoint {
        guard let system = system(of: kind), let slot = system.kinds.firstIndex(of: kind) else {
            return MapPoint(x: mapWidth / 2, y: mapHeight / 2)
        }
        let count = Double(system.kinds.count)
        // Start a little off vertical, and turn each system the other way, so routes between
        // systems don't run through a planet.
        let turn = systems.firstIndex(of: system).map { $0.isMultiple(of: 2) ? 1.0 : -1.0 } ?? 1
        let angle = (-90.0 + 30.0 * turn + 360.0 / count * Double(slot)) * .pi / 180
        let radius = orbitRadius + (slot.isMultiple(of: 2) ? 0 : 28)
        return MapPoint(x: system.center.x + radius * cos(angle), y: system.center.y + radius * sin(angle))
    }

    // MARK: Sites

    public static func packID(for kind: PuzzleKind) -> String { packPrefix + kind.rawValue }

    public static func isExpedition(_ packID: String) -> Bool { packID.hasPrefix(packPrefix) }

    public static func kind(ofPack packID: String) -> PuzzleKind? {
        ExpeditionCosmos.ID.parse(packID: packID)?.kind ?? JourneyAnomaly.pack(id: packID)?.levels.first?.kind
    }

    private static let packs: [PuzzleKind: PuzzlePack] = {
        var result: [PuzzleKind: PuzzlePack] = [:]
        for (index, system) in systems.enumerated() {
            for kind in system.kinds {
                let id = packID(for: kind)
                let levels = siteDifficulties.enumerated().map { site, difficulty in
                    PackLevel(ref: PackLevelRef(packID: id, index: site), kind: kind, difficulty: difficulty,
                              seed: Seeds.combine(Seeds.code(for: id), UInt64(site)), size: nil)
                }
                var stages: [PuzzlePack.Stage] = []
                for difficulty in siteDifficulties {
                    if let last = stages.last, last.difficulty == difficulty {
                        stages[stages.count - 1] = .init(kind: kind, difficulty: difficulty, count: last.count + 1, size: nil)
                    } else {
                        stages.append(.init(kind: kind, difficulty: difficulty, count: 1, size: nil))
                    }
                }
                result[kind] = PuzzlePack(id: id, name: kind.displayName, regionID: "expedition-\(index)",
                                          origin: "\(system.name) system", blurb: kind.tagline,
                                          stages: stages, levels: levels)
            }
        }
        return result
    }()

    /// A planet's landing sites, as a pack.
    public static func pack(for kind: PuzzleKind) -> PuzzlePack? { packs[kind] }

    public static func pack(id: String) -> PuzzlePack? {
        if JourneyAnomaly.isAnomaly(id) { return JourneyAnomaly.pack(id: id) }
        guard let parsed = ExpeditionCosmos.ID.parse(packID: id) else { return nil }
        return ExpeditionCosmos(id: parsed.id).pack(for: parsed.kind)
    }

    public static func level(_ ref: PackLevelRef) -> PackLevel? { pack(id: ref.packID)?.level(ref.index) }

    // MARK: The route

    /// Sites solved in one system, given the solved site indices per pack id.
    public static func sitesSolved(inSystem index: Int, solved: (String) -> Set<Int>) -> Int {
        guard systems.indices.contains(index) else { return 0 }
        return systems[index].kinds.reduce(0) { total, kind in
            total + solved(packID(for: kind)).filter { siteDifficulties.indices.contains($0) }.count
        }
    }

    /// Sites solved anywhere on the map at a level that is free to play: what counts toward
    /// achievements, so a site that needs Infinity never does.
    public static func freeLevelSitesSolved(solved: (String) -> Set<Int>) -> Int {
        kinds.reduce(0) { total, kind in
            total + solved(packID(for: kind)).filter {
                siteDifficulties.indices.contains($0) && Achievements.counts(siteDifficulties[$0])
            }.count
        }
    }

    /// How many systems, from the first, the player can travel to.
    public static func openSystems(solved: (String) -> Set<Int>) -> Int {
        var open = 1
        while open < systems.count, sitesSolved(inSystem: open - 1, solved: solved) >= sitesToChartNextSystem {
            open += 1
        }
        return open
    }

    public static func isOpen(_ kind: PuzzleKind, solved: (String) -> Set<Int>) -> Bool {
        guard let index = systemIndex(of: kind) else { return false }
        return index < openSystems(solved: solved)
    }

    /// A site is open when its planet is reachable and it is the first site, already solved,
    /// or the one after a solved site.
    public static func isOpen(_ ref: PackLevelRef, solved: (String) -> Set<Int>) -> Bool {
        if let id = JourneyAnomaly.mapID(of: ref.packID) {
            return ref.index == 0 && ExpeditionCosmos(id: id).isComplete(solved: solved)
        }
        guard let parsed = ExpeditionCosmos.ID.parse(packID: ref.packID) else { return false }
        return ExpeditionCosmos(id: parsed.id).isOpen(ref, solved: solved)
    }

    /// The planet the route suggests next: the first reachable planet with an unsolved site, in
    /// the systems the player may enter.
    public static func suggestedPlanet(solved: (String) -> Set<Int>,
                                       canEnter: (StarSystem) -> Bool = { _ in true }) -> PuzzleKind {
        let open = openSystems(solved: solved)
        let reachable = systems.prefix(open).filter(canEnter).flatMap(\.kinds)
        return reachable.first { kind in
            solved(packID(for: kind)).count < siteDifficulties.count
        } ?? reachable.last ?? .sudoku
    }
}
