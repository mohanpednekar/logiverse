import Foundation
import PuzzleCore

// Browser-only daily progress. The actual puzzle schedule, admission policy and
// streak math are shared with native PuzzleCore, but nothing is sent to Game Center.
struct WebDailyProgress: Codable {
    var player: UInt64
    var solved: [String: Set<PuzzleKind>] = [:]
    var starsOn: [DayKey: DayKey] = [:]
    var freeAttemptsUsed: [DayKey: Int] = [:]
    var best: [String: Double] = [:]

    var isValid: Bool {
        func valid(_ day: DayKey) -> Bool {
            (1970...2100).contains(day.year) && (1...12).contains(day.month) &&
                (1...31).contains(day.day) && DayKey(dayNumber: day.dayNumber) == day
        }
        return player != 0 && solved.count <= 50_000 && starsOn.count <= 10_000 &&
            starsOn.allSatisfy { valid($0.key) && valid($0.value) && $0.key <= $0.value } &&
            freeAttemptsUsed.count <= 10_000 && freeAttemptsUsed.allSatisfy { valid($0.key) && (0...10).contains($0.value) } &&
            best.count <= 50_000 && best.values.allSatisfy { $0.isFinite && $0 >= 0 }
    }
    func key(_ day: DayKey, _ tier: Difficulty) -> String { "\(day.description)|\(tier.rawValue)" }
    func kinds(_ day: DayKey, _ tier: Difficulty) -> [PuzzleKind] {
        DailyChallenge.kinds(on: day, tier: tier, player: player)
    }
    func clears(_ day: DayKey, _ tier: Difficulty) -> Set<PuzzleKind> {
        (solved[key(day, tier)] ?? []).intersection(kinds(day, tier))
    }
    func cleared(_ day: DayKey, _ tier: Difficulty) -> Bool {
        Set(kinds(day, tier)).isSubset(of: clears(day, tier))
    }
    var playedDays: Set<DayKey> {
        Set(solved.compactMap { key, value in
            guard !value.isEmpty, let day = key.split(separator: "|").first else { return nil }
            let parts = day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, (2026...2100).contains(parts[0]),
                  (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
            let parsed = DayKey(year: parts[0], month: parts[1], day: parts[2])
            guard DayKey(dayNumber: parsed.dayNumber) == parsed else { return nil }
            return parsed
        })
    }
    var mastered: Set<Difficulty> {
        let days = playedDays
        return DailyChallenge.masteredTiers { tier in Set(days.filter { cleared($0, tier) }) }
    }
    func open(_ day: DayKey) -> [Difficulty] {
        DailyChallenge.openTiers(mastered: mastered) { cleared(day, $0) }
    }
    func stardust(_ day: DayKey) -> Int {
        Difficulty.allCases.reduce(0) { $0 + clears(day, $1).count }
    }
    func tierCount(_ day: DayKey) -> Int {
        Difficulty.allCases.filter { cleared(day, $0) }.count
    }
    var nebulae: Set<DayKey> { Set(playedDays.filter { tierCount($0) >= 3 }) }
    var supernovae: Set<DayKey> { Set(playedDays.filter { tierCount($0) == 5 }) }
    func streak(_ today: DayKey) -> StreakSummary {
        Streak.summary(solves: starsOn, today: today, rules: StoreRules.bundled.streak, earliest: StoreRules.bundled.launchDay)
    }
    func freeAttempts(_ today: DayKey) -> Int {
        let earned = DailyRewards.freeAttempts(starStreak: streak(today).current,
            nebulaStreak: DailyRewards.currentRun(of: nebulae, through: today))
        return max(0, earned - (freeAttemptsUsed[today] ?? 0))
    }
    mutating func finish(_ session: GameSession, today: DayKey) {
        guard session.completed, let day = session.dailyDay else { return }
        let tier = session.puzzle.difficulty, kind = session.puzzle.kind
        guard kinds(day, tier).contains(kind) else { return }
        let key = key(day, tier)
        solved[key, default: []].insert(kind)
        if starsOn[day] == nil && (day < DailyChallenge.ladderStart || cleared(day, tier)) {
            starsOn[day] = today
        }
        let record = key + "|" + kind.rawValue
        if session.hintsUsed == 0, session.checksUsed == 0,
           best[record].map({ session.effectiveElapsed < $0 }) ?? true {
            best[record] = session.effectiveElapsed
        }
    }
}

struct WebDailyTier: Encodable {
    let id: String
    let name: String
    let open: Bool
    let mastered: Bool
    let puzzles: [WebDailyPuzzle]
}
struct WebDailyPuzzle: Encodable {
    let kind: String
    let name: String
    let completed: Bool
    let best: Double?
}
struct WebDailySummary: Encodable {
    let day: String
    let tiers: [WebDailyTier]
    let archive: [String]
    let stardust: Int
    let streak: Int
    let bestStreak: Int
    let stars: Int
    let nebulae: Int
    let supernovae: Int
    let constellations: Int
    let freeAttempts: Int

    init(_ progress: WebDailyProgress, day: DayKey, today: DayKey, region: String?) {
        let open = progress.open(day), mastered = progress.mastered
        tiers = DailyChallenge.tiers.map { tier in
            WebDailyTier(id: tier.rawValue, name: tier.displayName, open: open.contains(tier),
                mastered: mastered.contains(tier), puzzles: progress.kinds(day, tier).map { kind in
                    WebDailyPuzzle(kind: kind.rawValue, name: kind.displayName(regionCode: region),
                        completed: progress.clears(day, tier).contains(kind),
                        best: progress.best[progress.key(day, tier) + "|" + kind.rawValue])
                })
        }
        self.day = day.description
        archive = (0..<max(1, StoreRules.bundled.freeArchiveDays)).map { today.offset(by: -$0) }.filter {
            AccessPolicy(entitlements: .none).access(toDaily: $0, today: today).isPlayable
        }.map(\.description)
        stardust = progress.stardust(day)
        let current = progress.streak(today)
        streak = current.current
        bestStreak = current.best
        stars = current.stars.count
        nebulae = progress.nebulae.count
        supernovae = progress.supernovae.count
        constellations = DailyRewards.constellations(stars: current.stars)
        freeAttempts = progress.freeAttempts(today)
    }
}
