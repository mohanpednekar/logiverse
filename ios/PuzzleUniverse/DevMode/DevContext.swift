import PuzzleCore

/// Where the player is when they open dev mode: a tab, or a game opened from one.
enum DevScreen: Hashable, CaseIterable {
    /// Any game on screen, on top of the screen it came from.
    case puzzle
    case today, worlds, expedition, league, profile

    init(_ tab: AppTab) {
        switch tab {
        case .today: self = .today
        case .worlds: self = .worlds
        case .expedition: self = .expedition
        case .league: self = .league
        case .profile: self = .profile
        }
    }

    var title: String {
        switch self {
        case .today: "Today"
        case .worlds: "Explore"
        case .expedition: "Expedition"
        case .league: "League"
        case .profile: "Profile"
        case .puzzle: "the open puzzle"
        }
    }

    /// The screens a game counts as: the puzzle itself, plus the place it belongs to, so a league
    /// try shows the league controls too.
    /// `savedIn` is where a resumed game came from (see `home`), which its route doesn't say.
    static func context(tab: AppTab, game: GameRoute?, savedIn: DevScreen? = nil) -> Set<DevScreen> {
        guard let game else { return [DevScreen(tab)] }
        var screens: Set<DevScreen> = [.puzzle]
        switch game {
        case .daily: screens.insert(.today)
        case .league: screens.insert(.league)
        case .expedition: screens.insert(.expedition)
        case .pack, .new: screens.insert(.worlds)
        case .resume: screens.insert(savedIn ?? DevScreen(tab))
        }
        return screens
    }

    /// The screen a saved game belongs to. Free play lives on Worlds, like the packs.
    static func home(daily: Bool, league: Bool, expedition: Bool) -> DevScreen {
        if daily { .today } else if league { .league } else if expedition { .expedition } else { .worlds }
    }
}

/// One section of the dev panel and the screens it belongs to. The panel opens on the sections
/// for the screen in view, with Show all for the rest. A new section declares its screens here
/// (see CLAUDE.md, "Dev mode").
enum DevSection: CaseIterable, Hashable {
    case save, time
    case openPuzzle, ladder, streak, flights, haptics, sky, photons, infinity
    case collections, achievements, friends, league, expedition
    case rawSave

    /// Where the section shows without Show all. `nil`: on every screen. Empty: only in Show all.
    var screens: Set<DevScreen>? {
        switch self {
        case .save, .time: nil
        case .openPuzzle: [.puzzle]
        case .ladder: [.today]
        case .streak: [.today, .profile]
        case .flights: [.today, .league]
        case .haptics: [.puzzle, .profile]
        case .sky: [.profile]
        case .photons: [.today, .worlds, .puzzle]
        case .infinity: [.today, .worlds, .expedition, .profile]
        case .collections: [.worlds]
        case .achievements: [.profile]
        case .friends: [.profile]
        case .league: [.league]
        case .expedition: [.expedition]
        case .rawSave: []
        }
    }

    func isShown(in context: Set<DevScreen>, showAll: Bool) -> Bool {
        if showAll { return true }
        guard let screens else { return true }
        return !screens.isDisjoint(with: context)
    }
}

/// Navigation, not game state. Context mode offers only sections relevant to
/// the current screen; Show all exposes the same small categories everywhere.
enum DevCategory: String, CaseIterable, Identifiable {
    case context, save, puzzle, daily, streak, flights, sky, wallet, collections, league, achievements, friends, advanced, previews
    var id: String { rawValue }
    var title: String {
        switch self {
        case .context: "Current screen"
        case .save: "Save & date"
        case .puzzle: "Open puzzle"
        case .daily: "Daily ladder"
        case .streak: "Streak"
        case .flights: "Sandbox flights"
        case .sky: "Sky rewards"
        case .wallet: "Photons & Infinity"
        case .collections: "Collections & Odyssey"
        case .league: "League"
        case .achievements: "Achievements"
        case .friends: "Friends"
        case .advanced: "Advanced"
        case .previews: "Previews"
        }
    }

    var sections: [DevSection] {
        switch self {
        case .context: []
        case .save: [.save, .time]
        case .puzzle: [.openPuzzle]
        case .daily: [.ladder]
        case .streak: [.streak]
        case .flights: [.flights]
        case .sky: [.sky]
        case .wallet: [.photons, .infinity]
        case .collections: [.collections, .expedition]
        case .league: [.league]
        case .achievements: [.achievements]
        case .friends: [.friends]
        case .advanced: [.rawSave]
        case .previews: [.haptics]
        }
    }

    static func available(in context: Set<DevScreen>, showAll: Bool) -> [Self] {
        allCases.filter { category in
            category == .save || category == .previews ||
                category.sections.contains { $0.isShown(in: context, showAll: showAll) }
        }
    }

    static func preferred(in context: Set<DevScreen>) -> Self {
        if context.contains(.puzzle) { return .puzzle }
        if context.contains(.league) { return .league }
        if context.contains(.today) { return .daily }
        if context.contains(.worlds) || context.contains(.expedition) { return .collections }
        return .streak
    }
}
