import Foundation
import PuzzleCore

// The native catalog and journey topology own every seed, level and unlock. Browser
// storage holds only which actual levels were completed and admitted map history.
struct WebJourneyProgress: Codable {
    var solved: [String: Set<Int>] = [:]
    var history = ExpeditionCosmosHistory()

    func solvedLevels(_ packID: String) -> Set<Int> { solved[packID] ?? [] }
    func finished(_ ref: PackLevelRef) -> Bool { solvedLevels(ref.packID).contains(ref.index) }
    func unlocked(_ ref: PackLevelRef) -> Bool {
        ref.index == 0 || finished(ref) || solvedLevels(ref.packID).contains(ref.index - 1)
    }
    mutating func finish(_ ref: PackLevelRef) {
        solved[ref.packID, default: []].insert(ref.index)
    }
    func worldOpen(_ ref: PackLevelRef) -> Bool {
        let catalog = PackCatalog.bundled
        guard let pack = catalog.pack(id: ref.packID), pack.level(ref.index) != nil,
              let active = catalog.activeCollection(baseID: WorldCollectionID.parse(pack.id)?.baseID ?? pack.id,
                                                    solved: solvedLevels)
        else { return false }
        let cycle = WorldCollectionID.parse(pack.id)?.cycle ?? 0
        return cycle <= (WorldCollectionID.parse(active.id)?.cycle ?? 0) && unlocked(ref)
    }
    var maps: [ExpeditionCosmos.ID] { [.curated] + history.activated }
    func journeyOpen(_ ref: PackLevelRef) -> Bool {
        if let id = JourneyAnomaly.mapID(of: ref.packID) {
            return maps.contains(id) && Expedition.isOpen(ref, solved: solvedLevels)
        }
        guard let parsed = ExpeditionCosmos.ID.parse(packID: ref.packID), maps.contains(parsed.id) else { return false }
        return ExpeditionCosmos(id: parsed.id).isOpen(ref, solved: solvedLevels)
    }
    var honors: [JourneyHonor] {
        JourneyHonors.earned(history: history, solved: solvedLevels).sorted { $0.id < $1.id }
    }
    var isValid: Bool {
        solved.count <= 50_000 && solved.allSatisfy { $0.key.utf8.count <= 300 && $0.value.count <= 5000 && $0.value.allSatisfy { (0..<5000).contains($0) } } &&
        history.activated.count <= 5000 && Set(history.activated).count == history.activated.count && history.activated.allSatisfy { id in
            switch id {
            case .curated: return false
            case .weeklyV1(let monday): return (1970...2100).contains(monday.year) && (1...12).contains(monday.month) && (1...31).contains(monday.day) && DayKey(dayNumber: monday.dayNumber) == monday && monday.isoWeekday == 1
            case .voyageV2(let started): return (0...4102444800).contains(started)
            case .journeyV3(let started, let galaxy): return (0...4102444800).contains(started) && JourneyTopology(started: started).mapID(galaxy) == id
            }
        }
    }
    var chapter: String { history.chapter(solved: solvedLevels).title }
    func canAdvance(now: Date) -> Bool {
        var copy = history
        return copy.advanceJourneyIfEligible(now: now, solved: solvedLevels) != nil
    }
    mutating func advance(now: Date) -> Bool {
        let snapshot = solved
        return history.advanceJourneyIfEligible(now: now) { snapshot[$0] ?? [] } != nil
    }
}

struct WebPackLevel: Encodable {
    let packID: String
    let index: Int
    let kind: String
    let difficulty: String
    let completed: Bool
    let open: Bool
    let premiumLocked: Bool
}
struct WebWorldCard: Encodable {
    let id: String
    let name: String
    let region: String
    let origin: String
    let collection: Int
    let solved: Int
    let count: Int
}
struct WebWorldSummary: Encodable {
    let worlds: [WebWorldCard]
    let selected: String?
    let cycles: Int
    let currentCycle: Int
    let levels: [WebPackLevel]
    init(_ progress: WebJourneyProgress, selected: String?, cycle: Int?, region: String?,
         admitted: (PackLevel) -> Bool) {
        let catalog = PackCatalog.bundled
        let cards = catalog.packs.map { base in
            let active = catalog.activeCollection(baseID: base.id, solved: progress.solvedLevels) ?? base
            return WebWorldCard(id: base.id, name: base.name,
                region: catalog.regions.first { $0.id == base.regionID }?.name ?? base.regionID,
                origin: base.origin, collection: (WorldCollectionID.parse(active.id)?.cycle ?? 0)+1,
                solved: progress.solvedLevels(active.id).count, count: active.levels.count)
        }
        worlds = cards
        self.selected = selected
        if let selected, let card = cards.first(where: { $0.id == selected }) {
            let maxCycle = card.collection - 1
            cycles = card.collection
            let chosen = min(max(0, cycle ?? maxCycle), maxCycle)
            currentCycle = chosen
            let pack = catalog.collection(baseID: selected, cycle: chosen)
            levels = (pack?.levels ?? []).map { level in
                WebPackLevel(packID: level.ref.packID, index: level.ref.index,
                    kind: level.kind.displayName(regionCode: region), difficulty: level.difficulty.displayName,
                    completed: progress.finished(level.ref),
                    open: progress.worldOpen(level.ref) && admitted(level), premiumLocked: false)
            }
        } else { cycles = 0; currentCycle = 0; levels = [] }
    }
}
struct WebJourneyPlanet: Encodable {
    let id: String
    let kind: String
    let solved: Int
    let count: Int
    let open: Bool
    let premiumLocked: Bool
    let x: Double
    let y: Double
}
struct WebJourneySystem: Encodable {
    let id: String
    let name: String
    let x: Double
    let y: Double
    let planets: [WebJourneyPlanet]
}
struct WebJourneyMap: Encodable {
    let index: Int
    let name: String
    let current: Bool
    let solved: Int
    let total: Int
}
struct WebHonor: Encodable {
    let id: String
    let kind: String
    let name: String
    let origin: String
    let hue: Double
    let equippable: Bool
    let equipped: Bool
}
func equippableHonor(_ honor: JourneyHonor) -> Bool {
    [.boardSkin, .galaxyTheme, .animatedTheme, .exclusiveSet].contains(honor.kind)
}
struct WebJourneySummary: Encodable {
    let chapter: String
    let maps: [WebJourneyMap]
    let selectedMap: Int
    let systems: [WebJourneySystem]
    let selectedPlanet: String?
    let suggestedPlanet: String?
    let levels: [WebPackLevel]
    let honors: [WebHonor]
    let anomaly: WebPackLevel?
    let canAdvance: Bool
    let nextAt: Double?
    init(_ progress: WebJourneyProgress, mapIndex: Int?, planet: PuzzleKind?, region: String?,
         now: Date, equipped: String?, admitted: (PackLevel) -> Bool) {
        chapter = progress.chapter
        let all = progress.maps
        selectedMap = min(max(mapIndex ?? all.count-1, 0), all.count-1)
        maps = all.enumerated().map { index, id in
            let map = ExpeditionCosmos(id: id)
            let name: String
            if case .journeyV3(let started, let galaxy) = id {
                let tree = JourneyTopology(started: started)
                let g = tree.galaxy(galaxy)
                name = [g.flatMap { found in tree.clusters.first { $0.index == found.clusterIndex }?.name }, g?.name].compactMap { $0 }.joined(separator: " · ")
            } else { name = index == 0 ? "First Cosmos" : "Cosmos " + String(index + 1) }
            return WebJourneyMap(index: index, name: name, current: index == all.count-1,
                solved: map.sitesSolved(solved: progress.solvedLevels), total: map.totalSites)
        }
        let index = min(max(mapIndex ?? all.count-1, 0), all.count-1)
        let map = ExpeditionCosmos(id: all[index])
        let policy = AccessPolicy(entitlements: .none)
        suggestedPlanet = map.suggestedPlanet(solved: progress.solvedLevels, canEnter: { policy.access(to: $0).isPlayable }).rawValue
        systems = map.systems.map { system in
            WebJourneySystem(id: system.id, name: system.name, x: system.center.x, y: system.center.y,
                planets: system.kinds.map { kind in
                    let point = map.position(of: kind), id = map.packID(for: kind)
                    return WebJourneyPlanet(id: kind.rawValue, kind: kind.displayName(regionCode: region),
                        solved: progress.solvedLevels(id).count, count: map.siteDifficulties(for: kind).count,
                        open: map.isOpen(kind, solved: progress.solvedLevels),
                        premiumLocked: !policy.access(to: system).isPlayable, x: point.x, y: point.y)
                })
        }
        if let planet, let pack = map.pack(for: planet) {
            selectedPlanet = planet.rawValue
            levels = pack.levels.map { level in
                let content = policy.access(toSite: level, started: progress.finished(level.ref))
                return WebPackLevel(packID: level.ref.packID, index: level.ref.index,
                    kind: level.kind.displayName(regionCode: region), difficulty: level.difficulty.displayName,
                    completed: progress.finished(level.ref),
                    open: progress.journeyOpen(level.ref) && content.isPlayable && admitted(level),
                    premiumLocked: !content.isPlayable)
            }
        } else { selectedPlanet = nil; levels = [] }
        if let level = JourneyAnomaly.pack(for: map.id)?.levels.first, progress.journeyOpen(level.ref) {
            let access = policy.access(toSite: level, started: progress.finished(level.ref))
            anomaly = WebPackLevel(packID: level.ref.packID, index: level.ref.index,
                kind: level.kind.displayName(regionCode: region), difficulty: level.difficulty.displayName,
                completed: progress.finished(level.ref), open: access.isPlayable && admitted(level),
                premiumLocked: !access.isPlayable)
        } else { anomaly = nil }
        honors = progress.honors.map { honor in
            WebHonor(id: honor.id, kind: honor.kind.rawValue, name: honor.name, origin: honor.origin,
                hue: honor.cosmeticHue, equippable: equippableHonor(honor), equipped: equipped == honor.id)
        }
        canAdvance = progress.canAdvance(now: now)
        nextAt = progress.history.nextJourneyAt?.timeIntervalSince1970
    }
}
