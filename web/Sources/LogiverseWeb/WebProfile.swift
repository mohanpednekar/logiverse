import Foundation
import PuzzleCore

// Profile and achievements are local browser records. No Game Center claims or synthetic
// progression. Existing v1–v3 records are retained; older per-kind solve counts were not saved.
struct WebProfileProgress: Codable {
    var achievements = AchievementProgress()
    var counts: [String: Int] = [:]
    var legacyCounts = false
    var reducedMotion = false
    var haptics = true

    var isValid: Bool {
        counts.count <= PuzzleKind.allCases.count * Difficulty.allCases.count &&
        counts.allSatisfy { (0...1_000_000_000).contains($0.value) && $0.key.utf8.count <= 100 } &&
        achievements.earnedOn.count <= AchievementID.allCases.count &&
        achievements.earnedOn.values.allSatisfy { $0.timeIntervalSince1970.isFinite }
    }
    mutating func catchUp(_ state: WebSave, today: DayKey, at now: Date) {
        let kinds = Set(PuzzleKind.allCases.filter { kind in cleared(state, kind).contains(where: Achievements.counts) })
        let first = Set((state.journey?.solved ?? [:]).filter { $0.value.contains(0) }.keys)
        achievements.catchUp(kindsSolved: kinds, firstLevelsSolved: first, streak: state.daily?.streak(today), at: now)
        legacyCounts = state.solved > 0
    }
    mutating func finished(_ session: GameSession, state: WebSave, today: DayKey, at now: Date,
                           localHour: Int?, localMinute: Int?, clearedDaily: Bool) {
        let kind = session.puzzle.kind, difficulty = session.puzzle.difficulty
        let key = "\(kind.rawValue)-\(difficulty.rawValue)"
        counts[key, default: 0] = min(1_000_000_000, counts[key, default: 0] + 1)
        var solve = AchievementSolve(session: session, at: now)
        if let localHour, (0..<24).contains(localHour) { solve.hour = localHour }
        if let localMinute, (0..<60).contains(localMinute) { solve.minute = localMinute }
        achievements.record(.solved(solve), at: now)
        if let day = session.dailyDay, let daily = state.daily {
            if clearedDaily, let level = DailyChallenge.tiers.firstIndex(of: difficulty) {
                let assisted = daily.kinds(day, difficulty).contains { daily.best[daily.key(day, difficulty) + "|" + $0.rawValue] == nil }
                achievements.record(.dailyLevelCleared(level: level, assisted: assisted), at: now)
            }
            achievements.record(.streak(daily.streak(today)), at: now)
        }
        if let level = session.packLevel, ExpeditionCosmos.ID.parse(packID: level.packID)?.id == .curated,
           let system = Expedition.system(of: kind), let journey = state.journey {
            achievements.record(.expeditionLanding(systemID: system.id, planet: kind.rawValue,
                planetsInSystem: Set(system.kinds.map(\.rawValue)), day: today), at: now)
            achievements.record(.expeditionSitesExplored(count: Expedition.freeLevelSitesSolved(solved: journey.solvedLevels)), at: now)
        }
    }
}

struct WebProfileRecord: Encodable {
    let kind: String
    let name: String
    let levels: [WebProfileLevel]
}
struct WebProfileLevel: Encodable {
    let difficulty: String
    let solved: Bool
    let count: Int
    let best: Double?
}
struct WebAchievement: Encodable {
    let id: String
    let title: String
    let detail: String
    let category: String
    let earned: Bool
    let earnedOn: Double?
    let available: Bool
}
struct WebCalendarDay: Encodable {
    let day: String
    let number: Int
    let weekday: Int
    let stardust: Int
    let star: Bool
    let nebula: Bool
    let supernova: Bool
    let frozen: Bool
    let repairable: Bool
    let playable: Bool
    let today: Bool
}
struct WebStreakProfile: Encodable {
    let current: Int
    let best: Int
    let freezes: Int
    let freezeSlots: Int
    let keysEarned: Int
    let milestones: [Int]
    let reached: [Int]
    let todayDone: Bool
    let month: Int
    let previousMonth: Int?
    let nextMonth: Int?
    let days: [WebCalendarDay]
    let stars: Int
    let constellations: Int
    let nebulae: Int
    let galaxies: Int
    let supernovae: Int
    let superbubbles: Int
    let freeAttempts: Int

    init(daily: WebDailyProgress, today: DayKey, requestedMonth: Int?) {
        let streak = daily.streak(today)
        let rules = StoreRules.bundled.streak
        let launch = StoreRules.bundled.launchDay
        let start = DayKey(year: launch.year, month: launch.month, day: 1)
        let end = DayKey(year: today.year, month: today.month, day: 1)
        let selected = DayKey(dayNumber: min(max(start.dayNumber, requestedMonth ?? end.dayNumber), max(start.dayNumber,end.dayNumber)))
        let first = DayKey(year: selected.year, month: selected.month, day: 1)
        let next = first.month == 12 ? DayKey(year: first.year+1, month: 1, day: 1) : DayKey(year: first.year, month: first.month+1, day: 1)
        let previous = first.offset(by: -1)
        let policy = AccessPolicy(entitlements: .none)
        let sky = PublicSky(stars: streak.stars, nebulae: Array(daily.nebulae), supernovae: Array(daily.supernovae))
        let starsSet = Set(streak.stars), frozenSet = Set(streak.frozenDays), repairSet = Set(streak.repairable)
        let nebulaSet = Set(sky.nebulae), supernovaSet = Set(sky.supernovae)
        current = streak.current; best = streak.best; freezes = streak.freezes; freezeSlots = streak.freezeSlots
        keysEarned = streak.keysEarned; milestones = rules.milestones; reached = streak.milestonesReached; todayDone = streak.todayDone
        month = first.dayNumber
        previousMonth = first > start ? DayKey(year: previous.year, month: previous.month, day: 1).dayNumber : nil
        nextMonth = next <= end ? next.dayNumber : nil
        days = (first.dayNumber..<next.dayNumber).map { value in
            let day = DayKey(dayNumber: value)
            return WebCalendarDay(day: day.description, number: day.day, weekday: day.isoWeekday,
                stardust: day <= today ? daily.stardust(day) : 0, star: starsSet.contains(day),
                nebula: nebulaSet.contains(day), supernova: supernovaSet.contains(day),
                frozen: frozenSet.contains(day), repairable: repairSet.contains(day),
                playable: policy.access(toDaily: day, today: today).isPlayable,
                today: day == today)
        }
        stars = sky.stars.count; constellations = sky.constellations.count; nebulae = sky.nebulae.count
        galaxies = sky.galaxies.count; supernovae = sky.supernovae.count; superbubbles = sky.starbursts.count
        freeAttempts = daily.freeAttempts(today)
    }
}
struct WebSkySpot: Encodable {
    let id: String
    let label: String
    let style: String
    let x: Double
    let y: Double
    let size: Double
}
struct WebSkyLine: Encodable { let x1: Double; let y1: Double; let x2: Double; let y2: Double }
struct WebSkyScene: Encodable {
    let spots: [WebSkySpot]
    let lines: [WebSkyLine]
    let shower: Double
    init(daily: WebDailyProgress, today: DayKey, yaw: Double?, pitch: Double?, travel: Double?, focus: String?) {
        let streak = daily.streak(today)
        let sky = PublicSky(stars: streak.stars, nebulae: Array(daily.nebulae), supernovae: Array(daily.supernovae))
        let map = SkyMap(sky, today: today)
        let focusPoint: SkyPoint?
        switch focus {
        case "star": focusPoint = sky.stars.last.flatMap { map.position(of: $0) }
        case "nebula": focusPoint = sky.nebulae.last.flatMap { map.position(of: $0) }
        case "supernova": focusPoint = sky.supernovae.last.flatMap { map.position(of: $0) }
        case "constellation": focusPoint = map.constellations.last?.center
        case "galaxy": focusPoint = map.galaxies.last?.center
        case "superbubble": focusPoint = map.starbursts.last?.center
        default: focusPoint = nil
        }
        func bounded(_ value: Double?, _ range: ClosedRange<Double>) -> Double {
            guard let value, value.isFinite else { return 0 }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        let camera = SkyCamera(lookingAt: focusPoint ?? map.home, travel: bounded(travel, SkyCamera.travels))
            .turned(right: bounded(yaw, (-2 * Double.pi)...(2 * Double.pi)), up: bounded(pitch, (-2 * Double.pi)...(2 * Double.pi)))
        let lens = camera.lens(width: 1000, height: 650)
        func spot(_ p: SkyPoint, id: String, label: String, style: String, radius: Double) -> WebSkySpot? {
            guard let pos = lens.spot(p), lens.shows(pos, radius: radius) else { return nil }
            return WebSkySpot(id: id, label: label, style: style, x: pos.x/10, y: pos.y/6.5,
                size: max(1, min(20, radius*pos.scale/10)))
        }
        var nodes: [WebSkySpot] = []
        for day in map.days {
            guard let p = map.position(of: day) else { continue }
            let style = sky.supernovae.contains(day) ? "supernova" : sky.nebulae.contains(day) ? "nebula" : "star"
            if let s = spot(p, id: day.description, label: "\(style.capitalized) · \(day.description)", style: style,
                            radius: style == "star" ? 0.16 : 0.65) { nodes.append(s) }
        }
        for (i, p) in map.upcoming.enumerated() {
            if let s = spot(p, id: "upcoming-\(i)", label: "Undiscovered star", style: "upcoming", radius: 0.13) { nodes.append(s) }
        }
        for (i, g) in map.galaxies.enumerated() {
            if let s = spot(g.center, id: "galaxy-\(i)", label: "Galaxy · \(g.days.first?.description ?? "")", style: "galaxy", radius: 1.4) { nodes.append(s) }
        }
        for (i, g) in map.starbursts.enumerated() {
            if let s = spot(g.center, id: "superbubble-\(i)", label: "Superbubble · \(g.days.first?.description ?? "")", style: "superbubble", radius: 1.6) { nodes.append(s) }
        }
        spots = nodes
        lines = map.constellations.flatMap { constellation in
            zip(constellation.points, constellation.points.dropFirst()).compactMap { a, b in
                guard let p = lens.spot(a), let q = lens.spot(b), lens.shows(p, radius: 0), lens.shows(q, radius: 0) else { return nil }
                return WebSkyLine(x1:p.x/10,y1:p.y/6.5,x2:q.x/10,y2:q.y/6.5)
            }
        }
        shower = map.meteorShower
    }
}
struct WebProfileSummary: Encodable {
    let solved: Int
    let kindsSolved: Int
    let worldsCompleted: Int
    let records: [WebProfileRecord]
    let achievements: [WebAchievement]
    let honors: [WebHonor]
    let legacyCounts: Bool
    let streak: WebStreakProfile?
    let sky: WebSkyScene?
    init(state: WebSave, today: DayKey, request: WebCommand?) {
        let profile = state.profile ?? WebProfileProgress(), journey = state.journey ?? WebJourneyProgress()
        solved = state.solved
        kindsSolved = PuzzleKind.allCases.filter { !cleared(state, $0).isEmpty }.count
        worldsCompleted = PackCatalog.bundled.packs.reduce(0) { result, base in
            let active = PackCatalog.bundled.activeCollection(baseID: base.id, solved: journey.solvedLevels) ?? base
            return result + (WorldCollectionID.parse(active.id)?.cycle ?? 0)
        }
        records = PuzzleKind.allCases.map { kind in
            WebProfileRecord(kind: kind.rawValue, name: kind.displayName(regionCode: state.regionCode), levels: Difficulty.allCases.map { tier in
                let key = "\(kind.rawValue)-\(tier.rawValue)"
                return WebProfileLevel(difficulty: tier.displayName, solved: cleared(state, kind).contains(tier),
                    count: profile.counts[key] ?? 0, best: kind == .sudoku ? state.best[tier.rawValue] : state.bestByKind?[key])
            })
        }
        achievements = Achievements.all.map { a in
            let date = profile.achievements.earnedDate(a.id)
            return WebAchievement(id: a.id.rawValue, title: a.title, detail: a.detail, category: a.category.rawValue,
                earned: date != nil, earnedOn: date?.timeIntervalSince1970, available: a.category != .leagues)
        }
        honors = journey.honors.map { h in
            WebHonor(id: h.id, kind: h.kind.rawValue, name: h.name, origin: h.origin, hue: h.cosmeticHue,
                equippable: equippableHonor(h), equipped: state.equippedHonor == h.id)
        }
        legacyCounts = profile.legacyCounts
        streak = state.daily.map { WebStreakProfile(daily: $0, today: today, requestedMonth: request?.month) }
        sky = request?.type == "profileSnapshot" && request?.includeSky == true
          ? state.daily.map { WebSkyScene(daily: $0, today: today, yaw: request?.skyYaw, pitch: request?.skyPitch, travel: request?.skyTravel, focus: request?.skyFocus) } : nil
    }
}
