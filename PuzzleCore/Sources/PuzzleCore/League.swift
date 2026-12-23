import Foundation

// Weekly leagues: a ladder of eight leagues ported from the Tens Hackathon ladder (groups of
// 100, the top moves up, the bottom drops, fewer tries the higher you climb).
//
// - League puzzles are their own puzzles, apart from the dailies: one round a day, the same for
//   everyone, in their own seed namespace. They are always free, and are played with no Hint and
//   no Check, so paying never helps a rank (see CLAUDE.md, "Paying never buys an edge").
// - Time is the score. A week's score is the sum of each day's best solve time; a day without a
//   solve, or a solve slower than `LeagueRules.dayCapSeconds`, counts as that cap. Lower wins.
//   In the week a player joins, only the days from the join day count, for the rivals too.
// - Until there are enough real players, each group is filled with seeded rivals drawn from the
//   ladder's long-run distribution, as in Tens. Everything here is pure and deterministic.

/// The eight leagues, lowest first. Raw values are stable (saved and shared); never renumber.
public enum League: Int, Codable, CaseIterable, Comparable, Identifiable, Sendable {
    case asteroid = 1
    case comet
    case moon
    case planet
    case magnetar
    case pulsar
    case quasar
    case singularity

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .asteroid: "Asteroid"
        case .comet: "Comet"
        case .moon: "Moon"
        case .planet: "Planet"
        case .magnetar: "Magnetar"
        case .pulsar: "Pulsar"
        case .quasar: "Quasar"
        case .singularity: "Singularity"
        }
    }

    public static func < (a: League, b: League) -> Bool { a.rawValue < b.rawValue }

    public var up: League? { League(rawValue: rawValue + 1) }
    public var down: League? { League(rawValue: rawValue - 1) }

    /// Tries allowed on each day's league puzzle: 8 in Asteroid down to 1 in Singularity, so
    /// consistency counts most where the competition is fiercest.
    public var triesPerDay: Int { LeagueRules.leagueCount + 1 - rawValue }
}

/// The ladder's numbers. Provisional balance: change them here, never ad hoc.
public enum LeagueRules {
    public static let leagueCount = League.allCases.count
    /// The player plus this many minus one rivals.
    public static let groupSize = 100
    /// A day with no solve, or a slower one, counts as this many seconds (30 minutes).
    public static let dayCapSeconds: Double = 30 * 60
    /// Seconds per open cell a typical player takes, by kind, on a league puzzle. Gives each
    /// day's reference time, which paces the seeded rivals (it isn't shown as a target).
    static let secondsPerOpenCell: [PuzzleKind: Double] = [
        .sudoku: 10, .jigsawSudoku: 11, .sumCages: 12, .futoshiki: 9, .latinSquare: 5,
        .skyscrapers: 9, .kropki: 9, .cageMath: 10, .takuzu: 4, .nonogram: 3,
    ]
    /// How far rival skill spreads, in powers of ten of solve time: the median rival matches the
    /// reference, the extremes take about 1.58x and 0.63x as long (Tens' value).
    static let skillSpanDecades = 0.4
    /// Day-to-day wobble of a rival's time, in powers of ten.
    static let rivalJitterDecades = 0.06
    /// The chance a rival solves a given day (the rest count the cap, like a missed day).
    static let rivalPlayChance = 0.85
    /// Settled weeks kept for the history.
    public static let resultHistory = 10

    /// Movement after a week in league n: the top (8 - n) eighths of the group move up, the bottom
    /// (n - 1) eighths drop, and the rest stay (at least an eighth). Asteroid has no drop and
    /// Singularity no climb.
    public static func bands(in league: League) -> (up: Int, stay: Int, down: Int) {
        let n = league.rawValue
        let up = groupSize * (leagueCount - n) / leagueCount
        let down = groupSize * (n - 1) / leagueCount
        return (up, groupSize - up - down, down)
    }

    /// Where a week finished at `rank` (1 = best) in `league` leads.
    public static func league(after rank: Int, in league: League) -> League {
        let (up, stay, _) = bands(in: league)
        if rank <= up { return league.up ?? league }
        if rank <= up + stay { return league }
        return league.down ?? league
    }

    /// Long-run share of players in a league if ranks were random: Binomial(7, 1/2), so
    /// Singularity settles at the top 1 in 128.
    public static func stationaryShare(_ league: League) -> Double {
        let n = leagueCount - 1, k = league.rawValue - 1
        var c = 1.0
        for i in 0..<k { c = c * Double(n - i) / Double(i + 1) }
        return c / pow(2, Double(n))
    }

    /// The skill band [low, high) a league's rivals come from (0 = slowest, 1 = fastest).
    public static func skillBand(_ league: League) -> ClosedRange<Double> {
        let low = League.allCases.filter { $0 < league }.reduce(0) { $0 + stationaryShare($1) }
        return low...(low + stationaryShare(league))
    }

    /// Solve time as a multiple of the reference for a skill quantile.
    static func timeMultiplier(skill: Double) -> Double { pow(10, skillSpanDecades * (0.5 - skill)) }

    /// A day's counted time: the solve time, or the cap for none or a slower one.
    public static func countedSeconds(_ best: Double?) -> Double {
        guard let best, best.isFinite, best > 0 else { return dayCapSeconds }
        return min(best, dayCapSeconds)
    }
}

/// A league week: Monday to Sunday on the player's own calendar, the same days the dailies use.
public struct LeagueWeek: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let monday: DayKey

    public init(containing day: DayKey) {
        monday = day.offset(by: 1 - day.isoWeekday)
    }

    public var days: [DayKey] { (0..<7).map { monday.offset(by: $0) } }
    public var next: LeagueWeek { LeagueWeek(containing: monday.offset(by: 7)) }
    public var sunday: DayKey { monday.offset(by: 6) }

    public func contains(_ day: DayKey) -> Bool { monday <= day && day <= sunday }

    /// ISO week id, such as "2026-W52".
    public var description: String {
        let thursday = monday.offset(by: 3)
        let ordinal = DayKey(year: thursday.year, month: 1, day: 1).days(to: thursday)
        return String(format: "%04d-W%02d", thursday.year, ordinal / 7 + 1)
    }

    public static func < (a: LeagueWeek, b: LeagueWeek) -> Bool { a.monday < b.monday }
}

/// One try at a day's league puzzle. Each try is a fresh board (the same for everyone), so a
/// retry never replays a puzzle the player has already seen.
public struct LeagueAttempt: Codable, Hashable, Sendable {
    public let day: DayKey
    /// 1-based.
    public let number: Int

    public init(day: DayKey, number: Int) {
        self.day = day
        self.number = max(1, number)
    }
}

/// The league puzzles: one kind a day, picked from a frozen pool, at a free difficulty.
public enum LeagueRound {
    /// Free for everyone, before and after the daily tiers.
    public static let difficulty: Difficulty = .medium
    /// Grid puzzles where every open cell needs an answer, so solve times compare fairly.
    /// Frozen: append only, and only from a day nobody has played (it changes the pick).
    public static let pool: [PuzzleKind] = [
        .sudoku, .futoshiki, .takuzu, .nonogram, .latinSquare,
        .skyscrapers, .kropki, .jigsawSudoku, .sumCages, .cageMath,
    ]
    static let salt: UInt64 = 0x4C45_4147_5545 // "LEAGUE"

    private static func dayCode(_ day: DayKey) -> UInt64 { UInt64(bitPattern: Int64(day.dayNumber)) }

    /// The day's kind, the same for every try and every league.
    public static func kind(on day: DayKey) -> PuzzleKind {
        pool[Int(Seeds.combine(salt, dayCode(day)) % UInt64(pool.count))]
    }

    public static func seed(for attempt: LeagueAttempt) -> UInt64 {
        Seeds.combine(salt, Seeds.code(for: kind(on: attempt.day)), dayCode(attempt.day), UInt64(attempt.number))
    }

    /// The board for a try. Uses the dailies' generator history so every app version builds the
    /// same board on the same day.
    public static func puzzle(for attempt: LeagueAttempt) -> Puzzle {
        PuzzleGenerator.generate(kind: kind(on: attempt.day), difficulty: difficulty, seed: seed(for: attempt),
                                 version: DailyChallenge.generatorVersion(on: attempt.day))
    }

    /// The board's id without building it (the same as `puzzle(for:).id`).
    public static func puzzleID(for attempt: LeagueAttempt) -> String {
        "\(kind(on: attempt.day).rawValue)-\(difficulty.rawValue)-\(seed(for: attempt))"
    }

    /// A typical solve time for a board (see `LeagueRules.secondsPerOpenCell`).
    public static func referenceSeconds(for puzzle: Puzzle) -> Double {
        let open = puzzle.givens.filter { $0 == nil }.count
        return Double(max(open, 1)) * (LeagueRules.secondsPerOpenCell[puzzle.kind] ?? 8)
    }

    /// The day's reference time (its first board's).
    public static func referenceSeconds(on day: DayKey) -> Double {
        referenceSeconds(for: puzzle(for: LeagueAttempt(day: day, number: 1)))
    }
}

/// A seeded rival in a group.
public struct LeagueRival: Hashable, Sendable {
    public let name: String
    /// Each day's counted seconds, Monday first.
    public let days: [Double]

    /// The total over days `from` (0 = Monday) up to, not including, `count`.
    public func seconds(from first: Int = 0, throughDay count: Int) -> Double {
        let upper = min(max(0, count), days.count)
        let lower = min(max(0, first), upper)
        return days[lower..<upper].reduce(0, +)
    }
}

public enum LeagueField {
    private static let names = [
        "Altair", "Antares", "Aurora", "Betelgeuse", "Capella", "Castor", "Cygnus", "Deneb", "Draco", "Electra",
        "Fomalhaut", "Halley", "Hydra", "Lyra", "Maia", "Mira", "Nebula", "Orion", "Pegasus", "Perseus",
        "Phoenix", "Polaris", "Pollux", "Procyon", "Rigel", "Sirius", "Spica", "Tycho", "Vega", "Zenith",
    ]

    /// The 99 rivals of a (week, league) group, the same for everyone. Skill is spread evenly
    /// across the league's band; each rival plays most days at its pace with a little wobble.
    /// `references` gives each day's reference seconds (Monday first); it defaults to the real
    /// league puzzles.
    public static func rivals(week: LeagueWeek, league: League, references: [Double]? = nil) -> [LeagueRival] {
        let refs = references ?? week.days.map(LeagueRound.referenceSeconds(on:))
        let band = LeagueRules.skillBand(league)
        let count = LeagueRules.groupSize - 1
        var rng = SeededRandom(seed: Seeds.combine(LeagueRound.salt, UInt64(bitPattern: Int64(week.monday.dayNumber)),
                                                   UInt64(league.rawValue)))
        return (0..<count).map { i in
            let skill = band.lowerBound + (Double(i) + 0.5) / Double(count) * (band.upperBound - band.lowerBound)
            let pace = LeagueRules.timeMultiplier(skill: skill)
            let days = refs.map { ref -> Double in
                let plays = rng.unit() < LeagueRules.rivalPlayChance
                let wobble = pow(10, LeagueRules.rivalJitterDecades * (2 * rng.unit() - 1))
                return plays ? LeagueRules.countedSeconds((ref * pace * wobble).rounded()) : LeagueRules.dayCapSeconds
            }
            let name = "\(names[rng.int(below: names.count)]) \(10 + rng.int(below: 90))"
            return LeagueRival(name: name, days: days)
        }
    }

    /// 1-based rank among the rivals by total seconds (lower is better); the player wins ties.
    public static func rank(seconds: Double, among rivals: [Double]) -> Int {
        1 + rivals.filter { $0 < seconds }.count
    }
}

/// One day's tries.
public struct LeagueDay: Codable, Hashable, Sendable {
    public var triesUsed = 0
    /// The fastest solve that day, in seconds.
    public var bestSeconds: Double?
    /// The try under way (started and not solved), if any.
    public var openTry: Int?
    /// When the player tapped Start on the open try (seconds since 1970). Its time runs from here on
    /// the real clock, so pausing, leaving the game or losing the saved board never stops it.
    public var openedAt: Double?

    public init() {}

    private enum CodingKeys: String, CodingKey { case triesUsed, bestSeconds, openTry, openedAt }

    /// Lenient, so a field added later never makes an older save unreadable.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        triesUsed = try c.decodeIfPresent(Int.self, forKey: .triesUsed) ?? 0
        bestSeconds = try c.decodeIfPresent(Double.self, forKey: .bestSeconds)
        openTry = try c.decodeIfPresent(Int.self, forKey: .openTry)
        openedAt = try c.decodeIfPresent(Double.self, forKey: .openedAt)
    }
}

/// How a settled week ended.
public struct LeagueResult: Codable, Hashable, Sendable {
    public enum Outcome: String, Codable, Sendable { case up, stay, down }

    public let week: LeagueWeek
    public let league: League
    public let rank: Int
    public let seconds: Double
    public let next: League

    public var outcome: Outcome { next > league ? .up : next < league ? .down : .stay }
}

/// The player's place on the ladder. A pure value: the app saves it and passes `today` in.
public struct LeagueState: Codable, Hashable, Sendable {
    public private(set) var league: League = .asteroid
    /// The week being played; every earlier week is settled. Nil until the player joins.
    /// It only moves forward, so a clock set back never reopens or resettles a week.
    public private(set) var week: LeagueWeek?
    /// Tries by day (`DayKey.description`), for the week being played.
    public private(set) var days: [String: LeagueDay] = [:]
    /// Settled weeks, oldest first.
    public private(set) var results: [LeagueResult] = []
    /// The newest result the player has acknowledged.
    public private(set) var seenResult: LeagueWeek?
    /// The day the player joined. In that first week only the days from it on count, for the
    /// player and the rivals alike, so joining midweek doesn't start with missed days.
    public private(set) var joinedDay: DayKey?
    /// The latest day the league has seen. Tries and solves on any earlier day are refused, so
    /// setting the date back never reopens a missed day.
    public private(set) var latestDay: DayKey?
    /// The newest week whose promotion flight has played, so the flight plays only once.
    public private(set) var flownResult: LeagueWeek?

    public init() {}

    private enum CodingKeys: String, CodingKey { case league, week, days, results, seenResult, joinedDay, latestDay, flownResult }

    /// Lenient, so a field added later never makes an older save unreadable.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        league = try c.decodeIfPresent(League.self, forKey: .league) ?? .asteroid
        week = try c.decodeIfPresent(LeagueWeek.self, forKey: .week)
        days = try c.decodeIfPresent([String: LeagueDay].self, forKey: .days) ?? [:]
        results = try c.decodeIfPresent([LeagueResult].self, forKey: .results) ?? []
        seenResult = try c.decodeIfPresent(LeagueWeek.self, forKey: .seenResult)
        joinedDay = try c.decodeIfPresent(DayKey.self, forKey: .joinedDay)
        latestDay = try c.decodeIfPresent(DayKey.self, forKey: .latestDay)
        flownResult = try c.decodeIfPresent(LeagueWeek.self, forKey: .flownResult)
    }

    /// Whether `today` is a day the league can still be played on: in the week being played and
    /// not before the latest day seen.
    private func isPlayable(_ today: DayKey) -> Bool {
        guard let week, week.contains(today) else { return false }
        return latestDay.map { today >= $0 } ?? true
    }

    private mutating func see(_ today: DayKey) {
        if latestDay.map({ today > $0 }) ?? true { latestDay = today }
    }

    public var hasJoined: Bool { week != nil }

    /// Joins in Asteroid the first time, in the week of `today`.
    public mutating func join(today: DayKey) {
        guard week == nil else { return }
        week = LeagueWeek(containing: today)
        joinedDay = today
        see(today)
    }

    /// Settles every finished week before `today`'s, in order, and returns the new results.
    /// `rivals` is replaceable in tests.
    @discardableResult
    public mutating func settle(today: DayKey,
                                rivals: (LeagueWeek, League) -> [LeagueRival] = { LeagueField.rivals(week: $0, league: $1) }) -> [LeagueResult] {
        guard var playing = week else { return [] }
        let current = LeagueWeek(containing: today)
        guard playing < current else {
            if playing == current { see(today) }
            return []
        }
        var added: [LeagueResult] = []
        while playing < current {
            let played = playing.days.contains { day($0).bestSeconds != nil }
            let first = firstDay(of: playing)
            let seconds = weekSeconds(playing, from: first)
            // A week without a solve finishes last, without building the rivals.
            let rank = played
                ? LeagueField.rank(seconds: seconds, among: rivals(playing, league).map { $0.seconds(from: first, throughDay: 7) })
                : LeagueRules.groupSize
            let next = LeagueRules.league(after: rank, in: league)
            added.append(LeagueResult(week: playing, league: league, rank: rank, seconds: seconds, next: next))
            league = next
            playing = playing.next
            // Only the first week can hold solves; once an empty week reaches Asteroid, the
            // rest of a long absence changes nothing.
            if !played && league == .asteroid { break }
        }
        week = current
        see(today)
        days = days.filter { key, _ in DayKey(leagueKey: key).map(current.contains) ?? false }
        results = Array((results + added).suffix(LeagueRules.resultHistory))
        return added
    }

    public func day(_ day: DayKey) -> LeagueDay { days[day.description] ?? LeagueDay() }

    /// Tries left on `today`'s puzzle (none while a past week is unsettled or before joining).
    public func triesLeft(today: DayKey) -> Int {
        guard isPlayable(today) else { return 0 }
        return max(0, league.triesPerDay - day(today).triesUsed)
    }

    /// The try under way today, if any.
    public func openAttempt(today: DayKey) -> LeagueAttempt? {
        guard isPlayable(today), let n = day(today).openTry else { return nil }
        return LeagueAttempt(day: today, number: n)
    }

    /// The try that starting a new one would spend (its board can be shown before it's spent),
    /// or nil when none are left. Changes nothing.
    public func nextAttempt(today: DayKey) -> LeagueAttempt? {
        guard triesLeft(today: today) > 0 else { return nil }
        return LeagueAttempt(day: today, number: day(today).triesUsed + 1)
    }

    /// Spends a try on today's puzzle and returns it, or nil when none are left. A try under way
    /// is abandoned (it never scores). Its clock starts when the player taps Start (`markOpened`).
    public mutating func startAttempt(today: DayKey) -> LeagueAttempt? {
        guard triesLeft(today: today) > 0 else { return nil }
        var record = day(today)
        record.triesUsed += 1
        record.openTry = record.triesUsed
        record.openedAt = nil
        days[today.description] = record
        see(today)
        return LeagueAttempt(day: today, number: record.triesUsed)
    }

    /// Starts the open try's clock at `time` (seconds since 1970), when the player taps Start.
    /// Later calls change nothing, so reopening the board never restarts the clock.
    public mutating func markOpened(_ attempt: LeagueAttempt, at time: Double) {
        var record = day(attempt.day)
        guard record.openTry == attempt.number, record.openedAt == nil else { return }
        record.openedAt = time
        days[attempt.day.description] = record
    }

    /// Seconds the open try has run at `time`, on the real clock (0 before it opened).
    public func elapsed(_ attempt: LeagueAttempt, at time: Double) -> Double? {
        let record = day(attempt.day)
        guard record.openTry == attempt.number, let opened = record.openedAt else { return nil }
        return max(0, (time - opened).rounded(.down))
    }

    /// Records a solve finished at `time` after `played` seconds of play counted by the game
    /// itself. It counts only for the open try, finished on its own day (`today`), and only
    /// unaided. Its time is the longer of the real time since Start and the time
    /// played, so pausing doesn't shorten it and neither does setting the clock back during
    /// play; a clock set back past Start doesn't count at all. (Leaving the game,
    /// solving elsewhere and then setting the clock back can't be caught on the device alone.) A faster time replaces the day's best. Returns
    /// true when it counted.
    @discardableResult
    public mutating func recordSolve(_ attempt: LeagueAttempt, at time: Double, played: Double, aided: Bool,
                                     today: DayKey) -> Bool {
        var record = day(today)
        guard attempt.day == today, isPlayable(today), !aided, record.openTry == attempt.number else { return false }
        if let opened = record.openedAt, time < opened { return false }
        let wall = record.openedAt.map { (time - $0).rounded(.down) } ?? 0
        let seconds = max(wall, played.isFinite ? played : 0, 1)
        record.openTry = nil
        record.openedAt = nil
        if record.bestSeconds.map({ seconds < $0 }) ?? true { record.bestSeconds = seconds }
        days[today.description] = record
        return true
    }

    /// The first day of `week` that counts (0 = Monday): the join day in the week the player
    /// joined, Monday otherwise.
    public func firstDay(of week: LeagueWeek) -> Int {
        guard let joinedDay, week.contains(joinedDay) else { return 0 }
        return week.monday.days(to: joinedDay)
    }

    /// The week's total so far: each day's counted time from day `from` (0 = Monday) up to and
    /// including `throughDay` (1 = Monday ... 7 = Sunday).
    public func weekSeconds(_ week: LeagueWeek, from first: Int = 0, throughDay count: Int = 7) -> Double {
        let upper = min(max(0, count), 7)
        let lower = min(max(0, first), upper)
        return week.days[lower..<upper].reduce(0) { $0 + LeagueRules.countedSeconds(day($1).bestSeconds) }
    }

    /// How many of this week's days count in the standings today: the days before today, plus
    /// today once it's solved or out of tries, so nobody looks behind for a day not yet played.
    public func countedDays(today: DayKey) -> Int {
        guard let week, week.contains(today) else { return 7 }
        let index = week.monday.days(to: today) // 0 = Monday
        let record = day(today)
        let todayDone = record.bestSeconds != nil || (record.triesUsed >= league.triesPerDay && record.openTry == nil)
        return index + (todayDone ? 1 : 0)
    }

    /// The newest settled week the player hasn't acknowledged yet.
    public var unseenResult: LeagueResult? {
        guard let last = results.last, seenResult.map({ $0 < last.week }) ?? true else { return nil }
        return last
    }

    public mutating func markResultSeen() {
        seenResult = results.last?.week ?? seenResult
    }

    /// The newest result, when it's a promotion the player hasn't been flown through yet: the
    /// space flight from the old league to the new one plays once, the first time it shows.
    public var promotionToFly: LeagueResult? {
        guard let last = unseenResult, last.outcome == .up,
              flownResult.map({ $0 < last.week }) ?? true else { return nil }
        return last
    }

    public mutating func markPromotionFlown(_ result: LeagueResult) {
        guard promotionToFly == result else { return }
        flownResult = result.week
    }
}

// MARK: Dev mode

extension LeagueState {
    /// Dev mode only: moves straight to another league, settling nothing.
    public mutating func devSetLeague(_ league: League) {
        self.league = league
    }

    /// Dev mode only: sets a day's best time (nil clears it), as if it had been solved.
    public mutating func devSetBest(_ seconds: Double?, on day: DayKey) {
        var record = self.day(day)
        record.bestSeconds = seconds
        days[day.description] = record
    }

    /// Dev mode only: shows the newest settled week's result again.
    public mutating func devShowLastResult() {
        seenResult = nil
        flownResult = nil
    }
}

extension DayKey {
    /// Reads `description`'s `yyyy-mm-dd`.
    init?(leagueKey text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}
