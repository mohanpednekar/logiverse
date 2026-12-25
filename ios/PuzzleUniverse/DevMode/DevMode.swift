import Foundation
import Observation
import PuzzleCore

/// Dev mode: test streaks, daily rewards, unlocks and Plus in minutes instead of days, like Tens.
///
/// - Only internal TestFlight builds have it. The TestFlight workflow passes
///   `LOGIVERSE_DEV_MODE=YES` to internal-only archives alone, which compiles in
///   `LOGIVERSE_DEV_MODE`; builds that can reach external testers or the App Store never get it.
///   A Debug build from Xcode shows it when launched with `-dev-mode`.
/// - It plays on its own save (`ProgressStore.devSaveKey`), so the player's progress is never
///   touched. Turning it off goes straight back to the real save, clock and purchases.
/// - Controls press the real game where the game has a control: Solve finishes the open puzzle
///   through the normal completion path (celebration, streak, rewards, haptics). Only the
///   shortcuts with no in-game equivalent (time skips, streak presets, pretend purchases) write
///   state directly.
///
/// New progression features (daily ladder, leagues, rewards, expedition) add their controls to
/// `DevPanelView` in the same change. See CLAUDE.md, "Dev mode".
enum DevMode {
    #if LOGIVERSE_DEV_MODE
    static let isCompiledIn = true
    #else
    static let isCompiledIn = false
    #endif

    /// Whether this build offers dev mode at all.
    static var isAvailable: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-dev-mode") { return true }
        #endif
        return isCompiledIn
    }
}

@MainActor
@Observable
final class DevModeController {
    /// Whether the dev save is in use.
    private(set) var isActive = false
    /// Whole days the dev clock runs ahead of the real one.
    private(set) var dayOffset = 0
    /// Pretend Plus: nil follows what's owned.
    private(set) var plus: Bool?
    /// Pretend Odyssey: nil follows what's owned.
    private(set) var odyssey: Bool?
    private(set) var allPacks = false
    /// Weak ownership avoids extending the lifetime of a game after navigation,
    /// but registration must be observable even when the dock first sees no game.
    @ObservationIgnored private weak var trackedGame: GameModel?
    var activeGame: GameModel? {
        get {
            access(keyPath: \.activeGame)
            return trackedGame
        }
        set {
            withMutation(keyPath: \.activeGame) { trackedGame = newValue }
        }
    }
    /// Whether a game is on screen (the Dev button moves out of the board's way).
    var gameOnScreen: Bool { activeGame != nil }
    /// The tab in view, so the panel opens on that screen's controls.
    var tab: AppTab = .today
    /// The screens in view now: the tab, or the game on screen and where it belongs.
    var context: Set<DevScreen> {
        let game = gameOnScreen ? activeGame : nil
        let savedIn = game.map {
            DevScreen.home(daily: $0.daily != nil, league: $0.league != nil, expedition: $0.isExpedition)
        }
        return DevScreen.context(tab: tab, game: game?.route, savedIn: savedIn)
    }
    /// Short feedback under the controls.
    var status = ""

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private weak var store: ProgressStore?
    @ObservationIgnored private weak var purchases: Purchases?
    @ObservationIgnored private let realNow: () -> Date
    /// Whether this build has dev mode (tests turn it on).
    @ObservationIgnored private let available: Bool

    private enum Key {
        static let active = "logiverse.dev.active"
        static let dayOffset = "logiverse.dev.day-offset"
        static let plus = "logiverse.dev.plus"
        static let odyssey = "logiverse.dev.odyssey"
        static let allPacks = "logiverse.dev.all-packs"
    }

    // Use the same real clock as ordinary play. Debug UI tests pin this
    // through launchClock's -today argument; release builds still use Date.init.
    init(defaults: UserDefaults = .standard, realNow: @escaping () -> Date = ProgressStore.launchClock(),
         available: Bool = DevMode.isAvailable) {
        self.defaults = defaults
        self.realNow = realNow
        self.available = available
        isActive = defaults.bool(forKey: Key.active)
        dayOffset = defaults.integer(forKey: Key.dayOffset)
        plus = defaults.object(forKey: Key.plus) as? Bool
        odyssey = defaults.object(forKey: Key.odyssey) as? Bool
        allPacks = defaults.bool(forKey: Key.allPacks)
    }

    /// Connects to the app's store and purchases, and resumes the dev save if it was on.
    func attach(store: ProgressStore, purchases: Purchases) {
        self.store = store
        self.purchases = purchases
        guard available else {
            isActive = false
            return
        }
        apply()
    }

    // MARK: The dev save

    func setActive(_ on: Bool) {
        guard available else { return }
        isActive = on
        defaults.set(on, forKey: Key.active)
        apply()
        status = on ? "Playing on the dev save. Your own progress is untouched." : "Back on your own save."
    }

    /// Starts the dev save from a copy of the player's progress.
    func copyPlayerSave() {
        guard isActive, let store else { return }
        store.copySave(from: ProgressStore.playerSaveKey)
        status = "Copied your progress into the dev save."
    }

    /// Empties the dev save (settings stay) and puts the clock back.
    func resetDevSave() {
        guard isActive, let store else { return }
        store.replaceSave(with: SaveData())
        setDayOffset(0)
        status = "The dev save is empty again."
    }

    private func apply() {
        guard let store else { return }
        let on = isActive && available
        store.switchSave(to: on ? ProgressStore.devSaveKey : ProgressStore.playerSaveKey)
        // Whole calendar days in the local time zone, so a skip always lands on the next
        // `DayKey`, daylight saving or not.
        let days = on ? dayOffset : 0
        let realNow = realNow
        store.setClock {
            let now = realNow()
            return Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        }
        purchases?.devPlus = on ? plus : nil
        purchases?.devOdyssey = on ? odyssey : nil
        purchases?.devAllPacks = on && allPacks
        if let purchases, purchases.hasLoaded || purchases.devPlus != nil { store.setTokenPlan(purchases.hasPlus ? .infinity : .standard) }
    }

    // MARK: Time

    /// The day the game thinks it is.
    var today: DayKey { DayKey(date: store?.now() ?? realNow()) }

    func skip(days: Int) {
        guard isActive else { return }
        setDayOffset(dayOffset + days)
        status = "Skipped ahead \(days == 1 ? "a day" : "\(days) days")."
    }

    func backToRealDate() {
        guard isActive else { return }
        setDayOffset(0)
        status = "Back to the real date."
    }

    private func setDayOffset(_ days: Int) {
        dayOffset = days
        defaults.set(days, forKey: Key.dayOffset)
        apply()
    }

    // MARK: Dailies and streaks

    /// Today's daily ladder for this save's player: each level's five, Lunar first.
    var dailyLadder: [(tier: Difficulty, kinds: [PuzzleKind])] {
        guard let store else { return [] }
        let day = today
        return DailyChallenge.tiers.map { ($0, store.dailyKinds(day, tier: $0)) }
    }

    /// Puzzles solved across today's ladder, and how many it holds.
    var dailyProgress: (solved: Int, total: Int) {
        guard let store else { return (0, 0) }
        let ladder = dailyLadder
        return (store.dailySolvedCount(today, tiers: ladder.map(\.tier)), ladder.reduce(0) { $0 + $1.kinds.count })
    }

    /// Plays one daily through the real game, off screen, so completion, streak stars,
    /// rewards, the sky and stats all run as they would for a player. Returns false, playing
    /// nothing, once dev mode is off or the save has changed since `generation`, so a batch never
    /// carries on into the player's own save.
    private func play(_ kind: PuzzleKind, tier: Difficulty, day: DayKey, in store: ProgressStore,
                      generation: Int) async -> Bool {
        guard isActive, store.saveGeneration == generation else { return false }
        let game = GameModel(route: .daily(kind, day, tier: tier), store: store)
        await game.load()
        guard isActive, store.saveGeneration == generation else {
            game.stop()
            return false
        }
        game.solveForDev()
        game.stop()
        return true
    }

    private static let stopped = "Stopped: the save changed."

    /// Solves the next unsolved puzzle on today's ladder through the real game.
    func solveNextDaily() async {
        guard isActive, let store else { return }
        let day = today, generation = store.saveGeneration
        for level in dailyLadder {
            if let kind = level.kinds.first(where: { !store.dailyCompleted(day, tier: level.tier).contains($0) }) {
                guard await play(kind, tier: level.tier, day: day, in: store, generation: generation) else {
                    status = Self.stopped
                    return
                }
                status = "Solved today's \(level.tier.displayName) \(kind.displayName)."
                return
            }
        }
        status = "Today's ladder is all solved."
    }

    /// Solves the rest of the lowest level on today's ladder that isn't cleared, through the real
    /// game, which earns the day's star the first time.
    func clearNextLevel() async {
        guard isActive, let store else { return }
        let day = today, generation = store.saveGeneration
        guard let level = dailyLadder.first(where: { !store.dailyCleared(day, tier: $0.tier) }) else {
            status = "Today's ladder is all solved."
            return
        }
        for kind in level.kinds where !store.dailyCompleted(day, tier: level.tier).contains(kind) {
            guard await play(kind, tier: level.tier, day: day, in: store, generation: generation) else {
                status = Self.stopped
                return
            }
        }
        status = "Cleared today's \(level.tier.displayName)."
    }

    func solveAllDailies() async {
        guard isActive, let store else { return }
        let day = today, generation = store.saveGeneration
        for level in dailyLadder {
            for kind in level.kinds where !store.dailyCompleted(day, tier: level.tier).contains(kind) {
                guard await play(kind, tier: level.tier, day: day, in: store, generation: generation) else {
                    status = Self.stopped
                    return
                }
            }
        }
        status = "Solved all of today's ladder."
    }

    func clearToday() {
        guard isActive, let store else { return }
        let day = today
        store.editSave { Self.unsolve(day, in: &$0) }
        status = "Today's puzzles are unsolved."
    }

    /// A streak one day short of `length`, ending yesterday, so clearing today's first level
    /// reaches it (milestones, freezes and keys fire on the real clear).
    func streakOneShort(of length: Int) {
        guard isActive, let store, length > 1 else { return }
        let today = today, seed = store.playerSeed, tier = DailyChallenge.tiers[0]
        store.editSave { save in
            save.dailyCompleted = [:]
            save.dailySolvedOn = [:]
            save.dailyStarOn = [:]
            for back in 1..<length {
                let day = today.offset(by: -back)
                for kind in DailyChallenge.kinds(on: day, tier: tier, player: seed) {
                    Self.markSolved(kind, tier: tier, day: day, in: &save)
                }
            }
        }
        status = "Streak set to \(length - 1). Clear today's first level to reach \(length)."
    }

    /// Fills the sky with `days` days of rewards ending yesterday (`PublicSky.sample`): a star
    /// each day, with Nebulae and Supernovae among them. Clearing today's first level adds the next.
    func fillSky(days: Int) {
        guard isActive, days > 0 else { return }
        earn(.sample(days: days, endingOn: today.offset(by: -1)))
        status = "The sky has \(days) days of rewards. See it in Profile, Day streak: tap any reward."
    }

    /// Six perfect days ending yesterday, so clearing three of today's levels makes a Galaxy and
    /// clearing all five a Superbubble, through the real game.
    func oneDayShortOfGroups() {
        guard isActive else { return }
        let days = (1..<DailyRewards.starsPerConstellation).map { today.offset(by: -$0) }
        earn(PublicSky(stars: days, nebulae: days, supernovae: days))
        status = "Six perfect days. Clear three of today's levels for a \(DailyRewards.tierRewardGroup), all five for a \(DailyRewards.fullClearGroup)."
    }

    /// Replaces the dailies solved so far with the ones that earn `sample`.
    private func earn(_ sample: PublicSky) {
        guard isActive, let store else { return }
        let seed = store.playerSeed
        let nebulae = Set(sample.nebulae), supernovae = Set(sample.supernovae)
        store.editSave { save in
            save.dailyCompleted = [:]
            save.dailySolvedOn = [:]
            save.dailyStarOn = [:]
            for day in sample.stars {
                let cleared = supernovae.contains(day) ? DailyChallenge.tiers.count
                    : nebulae.contains(day) ? ProgressStore.tierRewardTiers : 1
                for tier in DailyChallenge.tiers.prefix(cleared) {
                    for kind in DailyChallenge.kinds(on: day, tier: tier, player: seed) {
                        Self.markSolved(kind, tier: tier, day: day, in: &save)
                    }
                }
            }
        }
    }

    /// Unsolves yesterday, to try freezes and repairs.
    func missYesterday() {
        guard isActive, let store else { return }
        let day = today.offset(by: -1)
        store.editSave { Self.unsolve(day, in: &$0) }
        status = "Yesterday is now missed."
    }

    func clearStreak() {
        guard isActive, let store else { return }
        store.editSave {
            $0.dailyCompleted = [:]
            $0.dailySolvedOn = [:]
            $0.dailyStarOn = [:]
            $0.keyedLevels = []
        }
        status = "No daily challenges solved, no streak."
    }

    // MARK: Tokens

    /// Sets the token bank to `count` (0 to 10), to try an empty bank, the ad top-up and the
    /// hourly refill without waiting. The game has no button for this.
    func setTokens(_ count: Int) {
        guard isActive, let store else { return }
        let now = store.now()
        let plan = store.tokenPlan
        let wallet = store.tokensNow
        store.editSave { $0.tokens = TokenBank(stored: min(count, wallet.capacity), since: now, plan: plan, purchased: wallet.purchased, earned: wallet.earned, leagueBonus: wallet.leagueBonus) }
        status = "Photons set to \(min(max(count, 0), wallet.capacity))."
    }

    /// Records a daily solved on its own day, and the day's star once a whole level is cleared.
    /// Only the streak presets use this: the game has no button for days already gone.
    private static func markSolved(_ kind: PuzzleKind, tier: Difficulty, day: DayKey, in save: inout SaveData) {
        let key = ProgressStore.dailyKey(day, tier: tier)
        save.dailyCompleted[key, default: []].insert(kind)
        var solvedOn = save.dailySolvedOn ?? [:]
        if solvedOn[day.description] == nil { solvedOn[day.description] = day }
        save.dailySolvedOn = solvedOn
        let set = DailyChallenge.kinds(on: day, tier: tier, player: save.playerSeed ?? 0)
        if Set(set).isSubset(of: save.dailyCompleted[key] ?? []), save.dailyStarOn?[day.description] == nil {
            var starOn = save.dailyStarOn ?? [:]
            starOn[day.description] = day
            save.dailyStarOn = starOn
        }
    }

    private static func unsolve(_ day: DayKey, in save: inout SaveData) {
        for tier in DailyChallenge.tiers { save.dailyCompleted[ProgressStore.dailyKey(day, tier: tier)] = nil }
        save.dailySolvedOn?[day.description] = nil
        save.dailyStarOn?[day.description] = nil
    }

    // MARK: Puzzles

    /// Finishes the open puzzle through the real completion path.
    @discardableResult
    func solveOpenPuzzle() -> Bool {
        guard isActive, let game = activeGame else { return false }
        let solved = game.solveForDev()
        status = solved ? "Solved." : "This puzzle couldn't be solved from here. Try Restart, then Solve."
        return solved
    }

    var canSolveOpenPuzzle: Bool { isActive && activeGame?.session?.completed == false }

    // MARK: Plus and packs

    func setPlus(_ value: Bool?) {
        guard isActive else { return }
        plus = value
        if let value { defaults.set(value, forKey: Key.plus) } else { defaults.removeObject(forKey: Key.plus) }
        apply()
    }

    func setOdyssey(_ value: Bool?) {
        guard isActive else { return }
        odyssey = value
        if let value { defaults.set(value, forKey: Key.odyssey) } else { defaults.removeObject(forKey: Key.odyssey) }
        apply()
    }

    func setAllPacks(_ on: Bool) {
        guard isActive else { return }
        allPacks = on
        defaults.set(on, forKey: Key.allPacks)
        apply()
    }

    func completeAllPacks() {
        guard isActive, let store else { return }
        let packs = PackCatalog.bundled.packs.map { store.activeWorldCollection($0) }
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            for pack in packs { solved[pack.id] = Set(pack.levels.map(\.ref.index)) }
            save.packsSolved = solved
        }
        status = "Every current collection is solved; new collections are ready."
    }

    func clearPacks() {
        guard isActive, let store else { return }
        // Expedition sites share the solved-levels store: leave them to their own controls.
        store.editSave { save in
            save.packsSolved = save.packsSolved?.filter { Expedition.isExpedition($0.key) }
            let worlds = Set(save.inProgress.compactMap { id, game in
                game.packLevel.flatMap { PackCatalog.bundled.pack(id: $0.packID) } == nil ? nil : id
            })
            save.inProgress = save.inProgress.filter { !worlds.contains($0.key) }
            save.recentIDs.removeAll { worlds.contains($0) }
            save.hiddenFromContinue?.subtract(worlds)
            save.paidSessionIDs?.subtract(worlds)
        }
        status = "No pack levels solved."
    }

    // MARK: Achievements

    func earnAllAchievements() {
        guard isActive, let store else { return }
        store.earnAllAchievements()
        status = "Every achievement is earned."
    }

    /// Clears them all; later solves earn them afresh.
    func clearAchievements() {
        guard isActive, let store else { return }
        store.editSave { $0.achievements = nil }
        status = "No achievements earned."
    }

    // MARK: League

    /// The league as the dev save has it.
    var league: LeagueState { store?.league ?? LeagueState() }

    func toggleScorePreview() {
        guard isActive, let store, store.saveKey == ProgressStore.devSaveKey else { return }
        var state = store.league
        if state.rulesVersion.isScoreBased {
            state.devLeaveScoredLeagues()
        } else {
            state.devUseWeeklyLeagues(today: CanonicalCalendar.globalLeague.day(at: store.now()), playerKey: max(1, store.playerSeed))
        }
        store.editSave { $0.league = state }
        store.flush()
        status = state.rulesVersion.isScoreBased ? "Weekly league preview enabled." : "Legacy league preview enabled."
    }

    /// Up or down a league straight away (the League screen joins the player first if needed).
    func moveLeague(by step: Int) {
        guard isActive, let store else { return }
        var state = store.league
        state.join(today: today)
        state.devUseTenLeagues()
        guard let next = state.rulesVersion.neighbor(of: state.league, step: step) else { return }
        state.devSetLeague(next)
        store.editSave { $0.league = state }
        status = "Now in \(next.displayName)."
    }

    /// Today's league best, as if a try had been solved in that time.
    func setLeagueBest(seconds: Double?) {
        guard isActive, let store else { return }
        var state = store.league
        state.join(today: today)
        state.devUseTenLeagues()
        state.devSetBest(seconds, on: today)
        store.editSave { $0.league = state }
        status = seconds.map { "Today's league best is \($0.clockString)." } ?? "Today's league best is cleared."
    }

    /// Skips to next Monday, which ends the league week; the League screen settles it.
    func skipToNextLeagueWeek() {
        guard isActive else { return }
        skip(days: 8 - today.isoWeekday)
        status = "Skipped to Monday. Open League to see last week's result."
    }

    func showLastLeagueResult() {
        guard isActive, let store else { return }
        var state = store.league
        state.devShowLastResult()
        store.editSave { $0.league = state }
        status = state.unseenResult == nil ? "No week has been settled yet." : "Last week's result shows in League again."
    }

    func leaveLeague() {
        guard isActive, let store else { return }
        store.editSave { $0.league = nil }
        status = "Left the league. Opening League joins Asteroid afresh."
    }

    // MARK: Expedition

    /// Lands on just enough sites in the last charted system to chart the next one.
    func chartNextSystem() {
        guard isActive, let store else { return }
        let cosmos = store.expeditionCosmos
        let open = store.expeditionOpenSystems
        guard open < cosmos.systems.count else {
            status = "Every star system is charted."
            return
        }
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            let lookup: (String) -> Set<Int> = { solved[$0] ?? [] }
            for kind in cosmos.systems[open - 1].kinds {
                for site in cosmos.siteDifficulties(for: kind).indices
                where cosmos.sitesSolved(inSystem: open - 1, solved: lookup) < cosmos.requiredSites(inSystem: open - 1) {
                    solved[cosmos.packID(for: kind), default: []].insert(site)
                }
            }
            save.packsSolved = solved
        }
        status = "Charted the route to \(cosmos.systems[open].name)."
    }

    func exploreEverySite() {
        guard isActive, let store else { return }
        let cosmos = store.expeditionCosmos
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            for kind in cosmos.kinds {
                solved[cosmos.packID(for: kind)] = Set(cosmos.siteDifficulties(for: kind).indices)
            }
            save.packsSolved = solved
        }
        status = "Every Expedition site is explored."
    }

    /// Preview a months-long chapter with genuine deterministic solved-leaf fixtures,
    /// exclusively in the isolated dev save. No ad, wallet, or Game Center reward.
    func previewJourney(_ target: JourneyChapter) {
        guard isActive, let store else { return }
        resetExpedition()
        let start = store.now().addingTimeInterval(-2 * ExpeditionCosmos.cooldown)
        store.editSave { save in
            var history = ExpeditionCosmosHistory()
            var solved = save.packsSolved ?? [:]
            func clearPlanet(_ map: ExpeditionCosmos, _ kind: PuzzleKind) {
                solved[map.packID(for: kind)] = Set(map.siteDifficulties(for: kind).indices)
            }
            func clearMap(_ id: ExpeditionCosmos.ID) {
                let map = ExpeditionCosmos(id: id)
                for kind in map.kinds { clearPlanet(map, kind) }
            }
            let curated = ExpeditionCosmos(id: .curated)
            if target >= .probe, let first = curated.kinds.first { clearPlanet(curated, first) }
            if target >= .expedition {
                for kind in curated.systems.prefix(2).flatMap(\.kinds) { clearPlanet(curated, kind) }
            }
            if target >= .traverse {
                clearMap(.curated)
                if let first = history.advanceJourneyIfEligible(now: start, solved: { solved[$0] ?? [] }) {
                    clearMap(first)
                    if target >= .voyage {
                        let roots = target == .odyssey ? 2 : 1
                        for root in 0..<roots {
                            let rootStart = start.addingTimeInterval(Double(root) * ExpeditionCosmos.cooldown)
                            while case .journeyV3(let started, let galaxy) = history.current,
                                  JourneyTopology(started: started).mapID(galaxy + 1) != nil,
                                  let next = history.advanceJourneyIfEligible(now: rootStart, solved: { solved[$0] ?? [] }) {
                                clearMap(next)
                            }
                            if root + 1 < roots,
                               let next = history.advanceJourneyIfEligible(now: rootStart.addingTimeInterval(ExpeditionCosmos.cooldown),
                                                                           solved: { solved[$0] ?? [] }) {
                                clearMap(next)
                            }
                        }
                    }
                }
            }
            save.packsSolved = solved
            save.expeditionCosmosHistory = history
            save.latestVoyageStart = history.current.startedAt
            save.journeyHonors = Dictionary(uniqueKeysWithValues:
                JourneyHonors.earned(history: history, solved: { solved[$0] ?? [] }).map { ($0.id, $0) })
        }
        store.flush()
        status = "Preview: \(store.journeyChapter.title). Dev save only."
    }

    func resetExpedition() {
        guard isActive, let store else { return }
        store.editSave { save in
            save.packsSolved = save.packsSolved?.filter { !Expedition.isExpedition($0.key) }
            save.expeditionLocation = nil
            save.expeditionCosmosLocations = nil
            save.expeditionCosmosHistory = nil
            save.journeyHonors = nil
            save.settings.journeyBoardSkin = nil
            save.settings.journeyTitle = nil
            if save.settings.sky?.hasPrefix("honor.v1.") == true { save.settings.sky = nil }
            let expeditionSessions = Set(save.inProgress.values.compactMap { session -> String? in
                guard let ref = session.packLevel, Expedition.isExpedition(ref.packID) else { return nil }
                return session.puzzle.id
            })
            save.inProgress = save.inProgress.filter { !expeditionSessions.contains($0.key) }
            save.recentIDs.removeAll { expeditionSessions.contains($0) }
            save.hiddenFromContinue?.subtract(expeditionSessions)
        }
        status = "Expedition is back at the start."
    }

    // MARK: Raw save (last resort)

    var saveJSON: String {
        guard let store else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(store.saveSnapshot)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    @discardableResult
    func applySaveJSON(_ text: String) -> Bool {
        guard isActive, let store, let decoded = try? JSONDecoder().decode(SaveData.self, from: Data(text.utf8)) else {
            status = "That isn't a valid save."
            return false
        }
        store.replaceSave(with: decoded)
        status = "Raw save applied."
        return true
    }
}
