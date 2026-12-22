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
    private(set) var allPacks = false
    /// The game on screen, for Solve.
    @ObservationIgnored weak var activeGame: GameModel? {
        didSet { gameOnScreen = activeGame != nil }
    }
    /// Whether a game is on screen (the Dev button moves out of the board's way).
    private(set) var gameOnScreen = false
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
        static let allPacks = "logiverse.dev.all-packs"
    }

    init(defaults: UserDefaults = .standard, realNow: @escaping () -> Date = Date.init,
         available: Bool = DevMode.isAvailable) {
        self.defaults = defaults
        self.realNow = realNow
        self.available = available
        isActive = defaults.bool(forKey: Key.active)
        dayOffset = defaults.integer(forKey: Key.dayOffset)
        plus = defaults.object(forKey: Key.plus) as? Bool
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
        purchases?.devAllPacks = on && allPacks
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

    /// Today's daily puzzles. The daily ladder replaces this list when it lands.
    var dailyKinds: [PuzzleKind] { PuzzleKind.allCases }

    /// Marks today's next unsolved daily as solved on time, as if the player had played it.
    func solveNextDaily() {
        guard isActive, let store else { return }
        let day = today
        guard let kind = dailyKinds.first(where: { !store.dailyCompleted(day).contains($0) }) else {
            status = "Today's dailies are all solved."
            return
        }
        store.editSave { Self.markSolved(kind, day: day, in: &$0) }
        status = "Solved today's \(kind.displayName)."
    }

    func solveAllDailies() {
        guard isActive, let store else { return }
        let day = today, kinds = dailyKinds
        store.editSave { save in
            for kind in kinds { Self.markSolved(kind, day: day, in: &save) }
        }
        status = "Solved all of today's dailies."
    }

    func clearToday() {
        guard isActive, let store else { return }
        let day = today.description
        store.editSave {
            $0.dailyCompleted[day] = nil
            $0.dailySolvedOn?[day] = nil
        }
        status = "Today's dailies are unsolved."
    }

    /// A streak one day short of `length`, ending yesterday, so solving one daily today reaches
    /// it (milestones, freezes and keys fire on the real solve).
    func streakOneShort(of length: Int) {
        guard isActive, let store, length > 1 else { return }
        let today = today, kind = dailyKinds.first ?? .sudoku
        store.editSave { save in
            save.dailyCompleted = [:]
            save.dailySolvedOn = [:]
            for back in 1..<length { Self.markSolved(kind, day: today.offset(by: -back), in: &save) }
        }
        status = "Streak set to \(length - 1). Solve a daily today to reach \(length)."
    }

    /// Unsolves yesterday, to try freezes and repairs.
    func missYesterday() {
        guard isActive, let store else { return }
        let day = today.offset(by: -1).description
        store.editSave {
            $0.dailyCompleted[day] = nil
            $0.dailySolvedOn?[day] = nil
        }
        status = "Yesterday is now missed."
    }

    func clearStreak() {
        guard isActive, let store else { return }
        store.editSave {
            $0.dailyCompleted = [:]
            $0.dailySolvedOn = [:]
            $0.keyedLevels = []
        }
        status = "No dailies solved, no streak."
    }

    private static func markSolved(_ kind: PuzzleKind, day: DayKey, in save: inout SaveData) {
        save.dailyCompleted[day.description, default: []].insert(kind)
        var solvedOn = save.dailySolvedOn ?? [:]
        if solvedOn[day.description] == nil { solvedOn[day.description] = day }
        save.dailySolvedOn = solvedOn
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

    func setAllPacks(_ on: Bool) {
        guard isActive else { return }
        allPacks = on
        defaults.set(on, forKey: Key.allPacks)
        apply()
    }

    func completeAllPacks() {
        guard isActive, let store else { return }
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            for pack in PackCatalog.bundled.packs { solved[pack.id] = Set(pack.levels.map(\.ref.index)) }
            save.packsSolved = solved
        }
        status = "Every pack level is solved."
    }

    func clearPacks() {
        guard isActive, let store else { return }
        // Expedition sites share the solved-levels store: leave them to their own controls.
        store.editSave { save in save.packsSolved = save.packsSolved?.filter { Expedition.isExpedition($0.key) } }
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

    /// Up or down a league straight away (the League screen joins the player first if needed).
    func moveLeague(by step: Int) {
        guard isActive, let store else { return }
        var state = store.league
        state.join(today: today)
        guard let next = League(rawValue: state.league.rawValue + step) else { return }
        state.devSetLeague(next)
        store.editSave { $0.league = state }
        status = "Now in \(next.displayName)."
    }

    /// Today's league best, as if a try had been solved in that time.
    func setLeagueBest(seconds: Double?) {
        guard isActive, let store else { return }
        var state = store.league
        state.join(today: today)
        state.devSetBest(seconds, on: today)
        store.editSave { $0.league = state }
        status = seconds.map { "Today's league best is \($0.clockString)." } ?? "Today's league best is cleared."
    }

    /// Skips to next Monday, which ends the league week; the League screen settles it.
    func skipToNextLeagueWeek() {
        guard isActive else { return }
        skip(days: 8 - today.isoWeekday)
        status = "Skipped to Monday. Open League in Explore to see last week's result."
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
        let open = store.expeditionOpenSystems
        guard open < Expedition.systems.count else {
            status = "Every star system is charted."
            return
        }
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            let lookup: (String) -> Set<Int> = { solved[$0] ?? [] }
            for kind in Expedition.systems[open - 1].kinds {
                for site in Expedition.siteDifficulties.indices
                where Expedition.sitesSolved(inSystem: open - 1, solved: lookup) < Expedition.sitesToChartNextSystem {
                    solved[Expedition.packID(for: kind), default: []].insert(site)
                }
            }
            save.packsSolved = solved
        }
        status = "Charted the route to \(Expedition.systems[open].name)."
    }

    func exploreEverySite() {
        guard isActive, let store else { return }
        store.editSave { save in
            var solved = save.packsSolved ?? [:]
            for kind in Expedition.kinds {
                solved[Expedition.packID(for: kind)] = Set(Expedition.siteDifficulties.indices)
            }
            save.packsSolved = solved
        }
        status = "Every Expedition site is explored."
    }

    func resetExpedition() {
        guard isActive, let store else { return }
        store.editSave { save in
            save.packsSolved = save.packsSolved?.filter { !Expedition.isExpedition($0.key) }
            save.expeditionLocation = nil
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
