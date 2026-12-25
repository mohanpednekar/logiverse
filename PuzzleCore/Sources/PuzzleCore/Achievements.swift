import Foundation

// Achievements: badges for things a player did, all earnable for free.
//
// - Achievements are attainable without purchases. All five difficulties are accessible; paid solo
//   convenience cannot change competitive scoring.
// - The engine is event-driven and platform-neutral. Every mode reports what happened
//   (`AchievementEvent`) and `AchievementProgress.record(_:at:)` answers with what was just
//   earned. The app owns saving and showing; the Android port can reuse the same rules.
// - Ids are stable: they are in save data and mirror Game Center achievement ids
//   (`Achievement.gameCenterID`). Never rename or remove one; add new ones at the end.
// - Skill achievements skip the easiest level (Lunar) so they stay meaningful; habit and
//   starting achievements count it. Timed ones are measured against how long a puzzle of that
//   type and size usually takes (`Achievements.typicalSeconds(for:)`), not a flat number, so a
//   tiny grid never makes them trivial.

public enum AchievementID: String, CaseIterable, Codable, Sendable, Identifiable {
    case firstLight
    case liftoff
    case polymath
    case cartographer
    case unaided
    case clockwork
    case nightOwl
    case earlyBird
    case steadyOrbit
    case promoted
    case eventHorizon
    case planetaryAlignment
    case lightYear
    case notRocketScience
    case piInTheSky
    case houstonNoProblem
    case gravityAssist
    case escapeVelocity
    case retrograde
    case spacedOut
    case reEntry
    case multiverse

    public var id: String { rawValue }
}

public struct Achievement: Hashable, Sendable, Identifiable {
    public enum Category: String, CaseIterable, Sendable {
        case puzzles = "Puzzles"
        case daily = "Daily"
        case streaks = "Streaks"
        case expedition = "Expedition"
        case leagues = "Leagues"
    }

    public let id: AchievementID
    public let title: String
    /// How to earn it, as one plain sentence.
    public let detail: String
    /// An SF Symbol name (the Android port maps these to its own icons).
    public let symbol: String
    public let category: Category

    /// The Game Center achievement id, for when mirroring is switched on.
    public var gameCenterID: String { "logiverse.achievement.\(id.rawValue)" }
}

/// What a player did. Each mode reports its own moments; the engine decides what they earn.
public enum AchievementEvent: Sendable {
    /// A counted solve in any mode (daily, pack, quick play, Expedition, league). Practice
    /// replays of an already solved daily are not reported.
    case solved(AchievementSolve)
    /// A whole daily level cleared. `level` counts from 0 (Lunar, then Solar, Stellar, then the
    /// Galactic and Cosmic). `assisted` is true if any puzzle in it used a hint or a check.
    case dailyLevelCleared(level: Int, assisted: Bool)
    /// The streak as it stands now, after a daily counted (see `Streak.summary`).
    case streak(StreakSummary)
    /// Expedition sites explored so far, at the levels that are free to play
    /// (`Expedition.freeLevelSitesSolved`).
    case expeditionSitesExplored(count: Int)
    /// A landing (a solved site) on an Expedition planet, on the player's local `day`.
    case expeditionLanding(systemID: String, planet: String, planetsInSystem: Set<String>, day: DayKey)
    /// A league week settled. `week` is that week's first day; `tier` is the tier the player is
    /// in afterwards, counted from 0 (the lowest), and `topTier` the highest tier's index.
    case leagueWeekSettled(week: DayKey, move: LeagueMove, tier: Int, topTier: Int, regainedPreviousLeague: Bool)
    /// The app was opened on the player's local `day`.
    case opened(day: DayKey)
}

public enum LeagueMove: String, Codable, Sendable {
    case promoted
    case stayed
    case demoted
}

/// One solve, as the achievement rules see it.
public struct AchievementSolve: Hashable, Sendable {
    public var kind: PuzzleKind
    public var difficulty: Difficulty
    public var seconds: TimeInterval
    /// How long this puzzle usually takes (`Achievements.typicalSeconds(for:)`).
    public var typicalSeconds: TimeInterval
    /// The player's local clock when it was solved.
    public var hour: Int
    public var minute: Int
    /// Different hints opened (a hint opened to its rule is still one).
    public var hints: Int
    public var checks: Int
    public var mistakes: Int
    public var packLevel: PackLevelRef?
    /// False for a solve with no clock (Expeditions): it can't earn a speed achievement.
    public var timed: Bool

    public init(kind: PuzzleKind, difficulty: Difficulty, seconds: TimeInterval, typicalSeconds: TimeInterval,
                hour: Int, minute: Int, hints: Int = 0, checks: Int = 0, mistakes: Int = 0,
                packLevel: PackLevelRef? = nil, timed: Bool = true) {
        self.timed = timed
        self.kind = kind
        self.difficulty = difficulty
        self.seconds = seconds
        self.typicalSeconds = typicalSeconds
        self.hour = hour
        self.minute = minute
        self.hints = hints
        self.checks = checks
        self.mistakes = mistakes
        self.packLevel = packLevel
    }

    /// Reads a finished session. `date` is when it was solved, in the player's time zone.
    public init(session: GameSession, at date: Date, calendar: Calendar = .current) {
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        self.init(kind: session.puzzle.kind, difficulty: session.puzzle.difficulty, seconds: session.effectiveElapsed,
                  typicalSeconds: Achievements.typicalSeconds(for: session.puzzle),
                  hour: clock.hour ?? 12, minute: clock.minute ?? 0, hints: session.hintsOpened,
                  checks: session.checksUsed, mistakes: session.mistakesMade, packLevel: session.packLevel,
                  timed: session.isTimed)
    }
}

/// What the rules need to know about the catalogue. Defaults to what ships.
public struct AchievementContext: Sendable {
    /// Puzzle types that count toward Polymath.
    public var kinds: Set<PuzzleKind>
    /// World packs whose first level counts toward Multiverse (Expedition is not a world pack).
    public var worldPackIDs: Set<String>

    public init(kinds: Set<PuzzleKind>, worldPackIDs: Set<String>) {
        self.kinds = kinds
        self.worldPackIDs = worldPackIDs
    }

    public static var standard: AchievementContext {
        AchievementContext(kinds: Set(PuzzleKind.releasedKindsV1), worldPackIDs: Set(PackCatalog.bundled.packs.map(\.id)))
    }
}

public enum Achievements {
    public static let all: [Achievement] = [
        Achievement(id: .firstLight, title: "First Light", detail: "Solve your first puzzle.",
                    symbol: "sparkles", category: .puzzles),
        Achievement(id: .liftoff, title: "Liftoff", detail: "Clear the Lunar level of a daily.",
                    symbol: "airplane.departure", category: .daily),
        Achievement(id: .polymath, title: "Polymath", detail: "Solve every type of puzzle at least once.",
                    symbol: "square.grid.3x3.fill", category: .puzzles),
        Achievement(id: .cartographer, title: "Cartographer", detail: "Explore \(cartographerSites) Expedition sites.",
                    symbol: "map.fill", category: .expedition),
        Achievement(id: .unaided, title: "Unaided",
                    detail: "Clear the Solar or Stellar level of a daily with no hints or checks.",
                    symbol: "brain.head.profile", category: .daily),
        Achievement(id: .clockwork, title: "Clockwork",
                    detail: "Solve a Solar or Stellar puzzle that usually takes over two minutes in under one.",
                    symbol: "stopwatch.fill", category: .puzzles),
        Achievement(id: .nightOwl, title: "Night Owl", detail: "Solve a puzzle between midnight and 4 AM.",
                    symbol: "moon.zzz.fill", category: .puzzles),
        Achievement(id: .earlyBird, title: "Early Bird", detail: "Solve a puzzle between 4 AM and 6 AM.",
                    symbol: "sunrise.fill", category: .puzzles),
        Achievement(id: .steadyOrbit, title: "Steady Orbit", detail: "Keep a 30-day streak without using a freeze.",
                    symbol: "circle.circle", category: .streaks),
        Achievement(id: .promoted, title: "Promoted", detail: "Move up a league for the first time.",
                    symbol: "arrow.up.circle.fill", category: .leagues),
        Achievement(id: .eventHorizon, title: "Event Horizon", detail: "Reach the Singularity league.",
                    symbol: "hurricane", category: .leagues),
        Achievement(id: .planetaryAlignment, title: "Planetary Alignment",
                    detail: "Land on every planet in one star system on the same day.",
                    symbol: "ellipsis.circle.fill", category: .expedition),
        Achievement(id: .lightYear, title: "Light Year", detail: "Keep a 365-day streak.",
                    symbol: "star.circle.fill", category: .streaks),
        Achievement(id: .notRocketScience, title: "Not Rocket Science",
                    detail: "Solve a Lunar puzzle that usually takes over a minute in under 30 seconds.",
                    symbol: "hare.fill", category: .puzzles),
        Achievement(id: .piInTheSky, title: "Pi in the Sky", detail: "Solve a puzzle at 3:14.",
                    symbol: "function", category: .puzzles),
        Achievement(id: .houstonNoProblem, title: "Houston, No Problem",
                    detail: "Finish a Solar or Stellar puzzle without a single mistake or check.",
                    symbol: "checkmark.seal.fill", category: .puzzles),
        Achievement(id: .gravityAssist, title: "Gravity Assist", detail: "Use exactly one hint and still finish.",
                    symbol: "lightbulb.fill", category: .puzzles),
        Achievement(id: .escapeVelocity, title: "Escape Velocity",
                    detail: "Solve three Solar or Stellar puzzles in a row, under five minutes in all, that usually take ten.",
                    symbol: "bolt.fill", category: .puzzles),
        Achievement(id: .retrograde, title: "Retrograde", detail: "Drop a league, then win it back the next week.",
                    symbol: "arrow.uturn.up.circle.fill", category: .leagues),
        Achievement(id: .spacedOut, title: "Spaced Out", detail: "Come back after 30 days away.",
                    symbol: "hand.wave.fill", category: .streaks),
        Achievement(id: .reEntry, title: "Re-entry", detail: "Save a streak with a freeze.",
                    symbol: "snowflake", category: .streaks),
        Achievement(id: .multiverse, title: "Multiverse", detail: "Solve the first level of every world pack.",
                    symbol: "square.stack.3d.up.fill", category: .puzzles),
    ]

    public static func info(_ id: AchievementID) -> Achievement {
        all.first { $0.id == id }!
    }

    // MARK: Thresholds

    /// All five daily levels are now attainable without a purchase.
    public static let freeDailyLevels = DailyChallenge.tiers.count
    /// Clockwork: under this many seconds, on a puzzle that usually takes at least `clockworkTypical`.
    public static let clockworkSeconds: TimeInterval = 60
    public static let clockworkTypical: TimeInterval = 120
    /// Not Rocket Science: a Lunar puzzle under this, that usually takes at least `rocketTypical`.
    public static let rocketSeconds: TimeInterval = 30
    public static let rocketTypical: TimeInterval = 60
    /// Escape Velocity: three solves in a row under this in all, that usually take `escapeTypical` in all.
    public static let escapeSeconds: TimeInterval = 300
    public static let escapeTypical: TimeInterval = 600
    /// Cartographer: as many sites as the shortest way across all five systems takes (three in
    /// each of four). Lumen alone, which is free, has 20 at the levels that count.
    public static let cartographerSites = 12
    public static let steadyOrbitDays = 30
    public static let lightYearDays = 365
    public static let spacedOutDays = 30

    /// The easiest difficulty, which daily ladders call Lunar.
    public static func isLunar(_ difficulty: Difficulty) -> Bool {
        difficulty == Difficulty.allCases.min()
    }

    /// All currently accessible difficulty tiers are achievement-eligible.
    public static func counts(_ difficulty: Difficulty) -> Bool {
        !StoreRules.bundled.needsPlus(difficulty)
    }

    /// Roughly how long a typical player takes on this puzzle, from the work it asks for:
    /// cells to fill (weighted by how much thought each takes), regions to colour or moves to make.
    /// It is a yardstick for the timed achievements, not a target shown to anyone.
    public static func typicalSeconds(for puzzle: Puzzle) -> TimeInterval {
        max(10, workSeconds(for: puzzle))
    }

    private static func workSeconds(for puzzle: Puzzle) -> TimeInterval {
        let open = Double((0..<puzzle.cellCount).filter { puzzle.givens.indices.contains($0) && puzzle.givens[$0] == nil }.count)
        switch puzzle.kind {
        case .sudoku, .jigsawSudoku, .sumCages, .futoshiki, .latinSquare, .kropki, .skyscrapers, .cageMath,
             .magicSquare, .knightsTour:
            return open * 6
        case .takuzu, .loneNumbers:
            return open * 2.5
        case .nonogram, .lightUp:
            return Double(puzzle.cellCount) * 2.5
        case .queens:
            return Double(puzzle.size) * 15
        case .maze:
            return Double(puzzle.solution.filter { $0 == 1 }.count) * 1.5
        case .shapeFit:
            return open * 3
        case .mapColouring:
            return Double(Set(puzzle.regions).count) * 6
        case .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles:
            return Double(puzzle.moveLimit ?? puzzle.cellCount) * 4
        }
    }
}

/// Everything earned and the little that the rules remember between events. Saved by the app.
public struct AchievementProgress: Codable, Hashable, Sendable {
    /// When each achievement was earned, by id raw value (strings, so a save from a newer app
    /// with more achievements still loads in an older one).
    public private(set) var earnedOn: [String: Date] = [:]
    private var kindsSolved: Set<String> = []
    private var firstLevelsSolved: Set<String> = []
    private var landingDay: DayKey?
    private var landings: [String: Set<String>] = [:]
    private var lastDemotion: DayKey?
    private var recentSolves: [RecentSolve] = []
    private var lastOpened: DayKey?

    private struct RecentSolve: Codable, Hashable {
        var seconds: TimeInterval
        var typical: TimeInterval
    }

    public init() {}

    public func isEarned(_ id: AchievementID) -> Bool { earnedOn[id.rawValue] != nil }

    public func earnedDate(_ id: AchievementID) -> Date? { earnedOn[id.rawValue] }

    public var earnedCount: Int { AchievementID.allCases.filter(isEarned).count }

    /// Puzzle types solved at least once, toward Polymath.
    public var kindsSolvedCount: Int { kindsSolved.count }

    /// Records what happened and returns what it just earned, in the order of `Achievements.all`.
    @discardableResult
    public mutating func record(_ event: AchievementEvent, at date: Date,
                                context: AchievementContext = .standard) -> [AchievementID] {
        var earned: Set<AchievementID> = []
        switch event {
        case .solved(let solve):
            earned = solved(solve, context: context)
        case .dailyLevelCleared(let level, let assisted):
            if level == 0 { earned.insert(.liftoff) }
            if (1..<Achievements.freeDailyLevels).contains(level), !assisted { earned.insert(.unaided) }
        case .streak(let summary):
            earned = streak(summary)
        case .expeditionSitesExplored(let count):
            if count >= Achievements.cartographerSites { earned.insert(.cartographer) }
        case .expeditionLanding(let system, let planet, let planets, let day):
            if landingDay != day {
                landingDay = day
                landings = [:]
            }
            landings[system, default: []].insert(planet)
            if !planets.isEmpty, landings[system, default: []].isSuperset(of: planets) {
                earned.insert(.planetaryAlignment)
            }
        case .leagueWeekSettled(let week, let move, let tier, let topTier, let regainedPreviousLeague):
            switch move {
            case .promoted:
                earned.insert(.promoted)
                if regainedPreviousLeague, let dropped = lastDemotion, dropped.days(to: week) == 7 { earned.insert(.retrograde) }
            case .demoted:
                lastDemotion = week
            case .stayed:
                break
            }
            if tier >= topTier { earned.insert(.eventHorizon) }
        case .opened(let day):
            if let last = lastOpened, last.days(to: day) >= Achievements.spacedOutDays { earned.insert(.spacedOut) }
            if lastOpened.map({ day > $0 }) ?? true { lastOpened = day }
        }
        return award(earned, at: date)
    }

    /// Brings an older save up to date with what its stats already show, without celebrating:
    /// solves before achievements existed still count toward First Light, Polymath, Multiverse
    /// and the streak ones.
    @discardableResult
    public mutating func catchUp(kindsSolved kinds: Set<PuzzleKind>, firstLevelsSolved packs: Set<String>,
                                 streak summary: StreakSummary?, at date: Date,
                                 context: AchievementContext = .standard) -> [AchievementID] {
        var earned: Set<AchievementID> = []
        kindsSolved.formUnion(kinds.map(\.rawValue))
        firstLevelsSolved.formUnion(packs)
        if !kindsSolved.isEmpty { earned.insert(.firstLight) }
        earned.formUnion(collections(context))
        if let summary { earned.formUnion(streak(summary)) }
        return award(earned, at: date)
    }

    /// Marks every achievement earned (Dev Mode and tests).
    public mutating func earnAll(at date: Date) {
        for id in AchievementID.allCases where !isEarned(id) { earnedOn[id.rawValue] = date }
    }

    // MARK: Rules

    private mutating func solved(_ solve: AchievementSolve, context: AchievementContext) -> Set<AchievementID> {
        // Achievement eligibility uses the same access matrix for every player.
        guard Achievements.counts(solve.difficulty) else { return [] }
        var earned: Set<AchievementID> = [.firstLight]
        kindsSolved.insert(solve.kind.rawValue)
        if let level = solve.packLevel, level.index == 0 { firstLevelsSolved.insert(level.packID) }
        earned.formUnion(collections(context))

        // Habit: any solve counts, Lunar included.
        if solve.hour < 4 { earned.insert(.nightOwl) } else if solve.hour < 6 { earned.insert(.earlyBird) }
        if solve.hour % 12 == 3, solve.minute == 14 { earned.insert(.piInTheSky) }
        if solve.hints == 1 { earned.insert(.gravityAssist) }

        // Skill: the speed ones are measured against the puzzle's size.
        let lunar = Achievements.isLunar(solve.difficulty)
        if lunar, solve.timed, solve.seconds < Achievements.rocketSeconds, solve.typicalSeconds >= Achievements.rocketTypical {
            earned.insert(.notRocketScience)
        }
        if lunar {
            recentSolves = [] // Escape Velocity needs three skill solves in a row.
        } else {
            if solve.timed, solve.seconds < Achievements.clockworkSeconds, solve.typicalSeconds >= Achievements.clockworkTypical {
                earned.insert(.clockwork)
            }
            if solve.mistakes == 0, solve.checks == 0 { earned.insert(.houstonNoProblem) }
            if solve.timed { recentSolves.append(RecentSolve(seconds: solve.seconds, typical: solve.typicalSeconds)) }
            recentSolves = Array(recentSolves.suffix(3))
            if recentSolves.count == 3,
               recentSolves.reduce(0, { $0 + $1.seconds }) < Achievements.escapeSeconds,
               recentSolves.reduce(0, { $0 + $1.typical }) >= Achievements.escapeTypical {
                earned.insert(.escapeVelocity)
            }
        }
        return earned
    }

    private func collections(_ context: AchievementContext) -> Set<AchievementID> {
        var earned: Set<AchievementID> = []
        if !context.kinds.isEmpty, kindsSolved.isSuperset(of: context.kinds.map(\.rawValue)) { earned.insert(.polymath) }
        if !context.worldPackIDs.isEmpty, firstLevelsSolved.isSuperset(of: context.worldPackIDs) {
            earned.insert(.multiverse)
        }
        return earned
    }

    /// Looks at the whole record, not just the current run, so a streak that has since ended
    /// still counts (an older save catching up, or a run that broke before this event).
    private func streak(_ summary: StreakSummary) -> Set<AchievementID> {
        var earned: Set<AchievementID> = []
        if summary.best >= Achievements.lightYearDays { earned.insert(.lightYear) }
        // Stars are only the solved days, so a run of consecutive stars had no freeze in it.
        let days = summary.stars.map(\.dayNumber).sorted()
        var run = 0, longest = 0, previous: Int?
        for day in days {
            run = previous.map { day == $0 + 1 } == true ? run + 1 : 1
            longest = max(longest, run)
            previous = day
        }
        if longest >= Achievements.steadyOrbitDays { earned.insert(.steadyOrbit) }
        // A freeze saved the streak when the run carried on to a solved day after it (perhaps
        // across more frozen days).
        let stars = Set(days)
        let frozen = Set(summary.frozenDays.map(\.dayNumber))
        let saved = frozen.contains { day in
            var next = day + 1
            while frozen.contains(next) { next += 1 }
            return stars.contains(next)
        }
        if saved { earned.insert(.reEntry) }
        return earned
    }

    private mutating func award(_ earned: Set<AchievementID>, at date: Date) -> [AchievementID] {
        let new = AchievementID.allCases.filter { earned.contains($0) && !isEarned($0) }
        for id in new { earnedOn[id.rawValue] = date }
        return new
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case earnedOn, kindsSolved, firstLevelsSolved, landingDay, landings, lastDemotion,
             recentSolves, lastOpened
    }

    /// Every field is optional on disk, so saves from older and newer apps both load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        earnedOn = try c.decodeIfPresent([String: Date].self, forKey: .earnedOn) ?? [:]
        kindsSolved = try c.decodeIfPresent(Set<String>.self, forKey: .kindsSolved) ?? []
        firstLevelsSolved = try c.decodeIfPresent(Set<String>.self, forKey: .firstLevelsSolved) ?? []
        landingDay = try c.decodeIfPresent(DayKey.self, forKey: .landingDay)
        landings = try c.decodeIfPresent([String: Set<String>].self, forKey: .landings) ?? [:]
        lastDemotion = try c.decodeIfPresent(DayKey.self, forKey: .lastDemotion)
        recentSolves = try c.decodeIfPresent([RecentSolve].self, forKey: .recentSolves) ?? []
        lastOpened = try c.decodeIfPresent(DayKey.self, forKey: .lastOpened)
    }
}
