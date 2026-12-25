import Foundation
import PuzzleCore

// This is explicitly practice, never a ranking or league reward source. It uses
// the native score-only challenges, admission clock, undo multipliers and reference
// math; identity is a local, independent random seed, not Game Center.
struct WebLeaguePractice: Codable {
    var days: [String: ScoredLeagueDay] = [:]
    var isValid: Bool { days.count <= 20_000 && days.values.allSatisfy { $0.playerKey != 0 && (1970...2100).contains($0.day.year) && (1...12).contains($0.day.month) && (1...31).contains($0.day.day) && DayKey(dayNumber: $0.day.dayNumber) == $0.day } }
    func key(_ day: DayKey, _ league: League) -> String { "\(day.description)|\(league.rawValue)" }
    func day(_ day: DayKey, league: League, player: UInt64) -> ScoredLeagueDay {
        days[key(day, league)] ?? ScoredLeagueDay(day: day, league: league, playerKey: player)
    }
    mutating func start(day today: DayKey, league: League, slot: Int, player: UInt64,
                        at timestamp: Double) -> LeagueScoring.Attempt? {
        var value = day(today, league: league, player: player)
        guard let challenge = value.descriptors.first(where: { $0.slot == slot }),
              let attempt = value.start(challenge, at: timestamp) else { return nil }
        days[key(today, league)] = value
        return attempt
    }
    mutating func finish(_ attempt: LeagueScoring.Attempt, session: GameSession,
                         at timestamp: Double) -> ScoredLeagueDay.Solve? {
        let id = key(attempt.day, attempt.league)
        guard var day = days[id], let result = day.finish(attempt, session: session, at: timestamp) else { return nil }
        days[id] = day
        return result
    }
    mutating func abandon(_ attempt: LeagueScoring.Attempt) -> Bool {
        let id = key(attempt.day, attempt.league)
        guard var day = days[id], day.abandon(attempt) else { return false }
        days[id] = day
        return true
    }
    func weekScore(today: DayKey, league: League, player: UInt64) -> Int {
        let monday = today.offset(by: 1-today.isoWeekday)
        return (0..<7).reduce(0) { $0 + day(monday.offset(by: $1), league: league, player: player).total }
    }
}
struct WebPracticeLeague: Encodable {
    let id: Int
    let name: String
    let slots: Int
    let counted: Int
    let undoMultiplier: Int
}
struct WebPracticeChallenge: Encodable {
    let slot: Int
    let kind: String
    let difficulty: String
    let available: Bool
    let solved: Bool
    let score: Double?
    let referenceSeconds: Double?
}
struct WebPracticeSummary: Encodable {
    let league: Int
    let name: String
    let leagues: [WebPracticeLeague]
    let challenges: [WebPracticeChallenge]
    let dailyScore: Double
    let weekScore: Double
    let hiddenSlots: Int
    init(_ practice: WebLeaguePractice, today: DayKey, league: League, player: UInt64, region: String?) {
        self.league = league.rawValue
        self.name = league.displayName
        leagues = League.allCases.map {
            WebPracticeLeague(id: $0.rawValue, name: $0.displayName,
                slots: LeagueScoring.dailySlots(in: $0), counted: LeagueScoring.countedSlots(in: $0),
                undoMultiplier: LeagueRules.undoPenaltyMultiplier(in: $0))
        }
        let day = practice.day(today, league: league, player: player)
        let cards = day.descriptors.map { c in
            let reference = LeagueScoring.Attempt(day: today, league: league, challenge: c,
                playerKey: player, completedSlots: day.completedSlots).map { LeagueScoring.reference(for: $0.puzzle()).seconds }
            return WebPracticeChallenge(slot: c.slot, kind: c.kind.displayName(regionCode: region),
                difficulty: c.difficulty.displayName, available: day.available(c), solved: day.completedSlots.contains(c.slot),
                score: day.solved[c.slot].map { Double($0.score)/Double(LeagueScoring.scale) }, referenceSeconds: reference)
        }
        challenges = cards
        hiddenSlots = LeagueScoring.dailySlots(in: league)-cards.count
        dailyScore = Double(day.total)/Double(LeagueScoring.scale)
        weekScore = Double(practice.weekScore(today: today, league: league, player: player))/Double(LeagueScoring.scale)
    }
}
