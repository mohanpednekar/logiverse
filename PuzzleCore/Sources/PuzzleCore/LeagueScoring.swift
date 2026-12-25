import Foundation

/// The approved V3 scored competition is versioned independently from all legacy
/// lower-is-better time boards. Persist integers (hundredths of a point), never Float ranks.
public enum LeagueScoring {
    public static let version = 3
    public static let scale = 100
    public static let maximumPuzzlePoints = 1_000
    public static let maximumPuzzleScore = maximumPuzzlePoints * scale

    public static func dailySlots(in league: League) -> Int { league == .singularity ? 6 : 5 }

    public static func countedSlots(in league: League) -> Int {
        [1, 2, 2, 3, 3, 4, 4, 5, 5, 6][LeagueRulesVersion.expanded.rank(league) - 1]
    }

    /// A compact deterministic key derived from the authenticated Game Center identity.
    /// It prevents straightforward shared-board practice, not modified-client cheating.
    public static func playerKey(for stableIdentity: String) -> UInt64? {
        guard !stableIdentity.isEmpty else { return nil }
        let hash = stableIdentity.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return max(1, Seeds.combine(0x4C45_4147_5545_0003, hash))
    }

    /// A first-five descriptor contains no board or solution. Their common schedule is
    /// identical for everyone in the same league and civil/UTC competition day.
    public struct Challenge: Codable, Hashable, Sendable, Identifiable {
        public let slot: Int
        public let kind: PuzzleKind
        public let difficulty: Difficulty
        public var id: Int { slot }
    }

    private static let firstPool: [PuzzleKind] = LeagueRound.pool
    private static let wildcardPool: [PuzzleKind] = [.sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .pegSolitaire, .sumCages, .cageMath]

    public static func challenges(on day: DayKey, league: League, completedSlots: Set<Int> = []) -> [Challenge] {
        let dayCode = UInt64(bitPattern: Int64(day.dayNumber))
        let common = Seeds.combine(0x5343_4F52_4544_0003, dayCode, UInt64(league.rawValue))
        var rng = SeededRandom(seed: common)
        let difficulty = LeagueRulesVersion.expanded.difficulty(in: league)
        var result = rng.shuffled(firstPool).prefix(5).enumerated().map {
            Challenge(slot: $0.offset + 1, kind: $0.element, difficulty: difficulty)
        }
        if league == .singularity, Set(1...5).isSubset(of: completedSlots) {
            let candidates = wildcardPool.filter { !result.map(\.kind).contains($0) }
            result.append(.init(slot: 6, kind: candidates[rng.int(below: candidates.count)], difficulty: .expert))
        }
        return result
    }

    /// An immutable ranked board identity. The raw player ID and any solution never
    /// enter the visible challenge descriptor. One ranked Start per slot; resume is
    /// not another attempt, and leaving does not stop the clock.
    public struct Attempt: Codable, Hashable, Sendable {
        public let day: DayKey
        public let league: League
        public let challenge: Challenge
        public let playerKey: UInt64

        public init?(day: DayKey, league: League, challenge: Challenge, playerKey: UInt64, completedSlots: Set<Int> = []) {
            guard playerKey != 0, LeagueScoring.challenges(on: day, league: league, completedSlots: completedSlots).contains(challenge) else { return nil }
            self.day = day
            self.league = league
            self.challenge = challenge
            self.playerKey = playerKey
        }

        public var seed: UInt64 {
            Seeds.combine(0x5343_4F52_4544_4244, UInt64(bitPattern: Int64(day.dayNumber)),
                          UInt64(league.rawValue), UInt64(challenge.slot), Seeds.code(for: challenge.kind), playerKey)
        }

        public var puzzleID: String { "\(challenge.kind.rawValue)-\(challenge.difficulty.rawValue)-\(seed)" }

        public func puzzle() -> Puzzle {
            PuzzleGenerator.generate(kind: challenge.kind, difficulty: challenge.difficulty, seed: seed,
                                     version: DailyChallenge.generatorVersion(on: day))
        }
    }

    /// A deterministic logical reference rather than a stopwatch on the CPU. Time is
    /// a calibrated human-equivalent estimate: easy forced steps and branching count
    /// differently, and an optional move baseline exists only where legal plans vary.
    public struct Reference: Codable, Hashable, Sendable {
        public let milliseconds: Int
        public let moves: Int?

        public init(milliseconds: Int, moves: Int? = nil) {
            self.milliseconds = min(86_400_000, max(1_000, milliseconds))
            self.moves = moves.map { min(1_000_000, max(1, $0)) }
        }

        public var seconds: Double { Double(milliseconds) / 1_000 }
    }

    /// Fixed V3 calibration envelope. These are human-scale planning weights, not
    /// empirical competitive player data. Recalibrating after a weekly occurrence
    /// opens requires a new reference version, not an edit to previous scores.
    public static func reference(for puzzle: Puzzle) -> Reference {
        if puzzle.kind.isMoveBased {
            var session = GameSession(puzzle: puzzle)
            var work = 0
            var moves = 0
            let limit = min(1_000, max(1, puzzle.moveLimit ?? puzzle.cellCount))
            while !session.completed, moves < limit {
                let choiceCount = min(12, max(1, session.legalMoves.count))
                guard let next = MoveRules.nextMove(in: puzzle, entries: session.entries, movesMade: session.movesMade),
                      session.make(next) else { break }
                work += 4_000 + (choiceCount - 1) * 250
                moves += 1
            }
            if session.completed, moves > 0 {
                return Reference(milliseconds: work, moves: puzzle.kind == .pegSolitaire ? nil : moves)
            }
            // Unsupported or malformed traces never advertise a fabricated optimal move count.
            return Reference(milliseconds: Int(Achievements.typicalSeconds(for: puzzle) * 1_000))
        }

        // Use the existing logical hint solver for the actual board. Trace the complete board where it fits within the
        // bounded logical decision envelope to keep visible pre-Start references practical.
        // The frozen board decision count scales the logical mix for oversized solo boards.
        // Fixed-cell grids are time-only; notes, paint and selection strategies cannot change a move baseline.
        var session = GameSession(puzzle: puzzle)
        let open = max(1, puzzle.givens.filter { $0 == nil }.count)
        let traceLimit = min(open, 256)
        var totalWeight = 0
        var observed = 0
        for _ in 0..<traceLimit {
            guard !session.completed else { break }
            let hint = Hints.next(for: session)
            let candidates = (hint?.focus ?? []) + Array(0..<puzzle.cellCount)
            guard let target = candidates.first(where: {
                puzzle.givens.indices.contains($0) && puzzle.givens[$0] == nil &&
                session.entries[$0] != puzzle.solution[$0]
            }) else { break }
            let weight: Int
            switch hint?.step {
            case .lastCell, .onlyPlace, .onlyNumber, .fullLine, .noThreeInARow, .followPath: weight = 100
            case .balance, .overlap, .lineLogic, .distinctLines, .deadEnd, .lightReach, .wallCount, .twinNumbers: weight = 125
            case .tryBoth, .wouldBlock, .keepJoined, .tightSpot: weight = 175
            case .fewestOptions, .none: weight = 200
            default: weight = 150
            }
            guard session.set(target, to: puzzle.solution[target]) else { break }
            totalWeight += weight
            observed += 1
        }
        let typical = Int(Achievements.typicalSeconds(for: puzzle) * 1_000)
        // Clamp and freeze the calibration rather than pretend the bounded logical trace
        // is an optimal proof of real-world time. Comparability is tested by kind/tier.
        let percent = observed > 0 ? min(200, max(100, (totalWeight + observed / 2) / observed)) : 100
        return Reference(milliseconds: typical * percent / 100)
    }

    /// An exact reference match is 100.00, faster is greater than 100, unsolved or
    /// absent is zero. Cap extreme scores at 1000.00 for deterministic bounded totals.
    /// Existing Undo time penalties belong in elapsed, no extra accuracy deduction.
    public static func score(reference: Reference, elapsed: TimeInterval, meaningfulMoves: Int?) -> Int {
        guard elapsed.isFinite, elapsed > 0 else { return 0 }
        let timeEfficiency = min(10, reference.seconds / max(1, elapsed))
        let efficiency: Double
        if let ideal = reference.moves {
            guard let meaningfulMoves, meaningfulMoves > 0 else { return 0 }
            efficiency = 0.8 * timeEfficiency + 0.2 * min(10, Double(ideal) / Double(meaningfulMoves))
        } else {
            efficiency = timeEfficiency
        }
        return min(maximumPuzzleScore, max(0, Int((efficiency * 100 * Double(scale)).rounded())))
    }

    public static func dailyTotal(_ scores: [Int], in league: League) -> Int {
        scores.map { min(max(0, $0), maximumPuzzleScore) }.sorted(by: >)
            .prefix(countedSlots(in: league)).reduce(0, +)
    }

    /// Competition ranking: equal integer totals receive exactly the same rank.
    /// No raw solve time or alternate tie-breaker is considered.
    public static func rank(score: Int, among rivals: [Int]) -> Int {
        1 + rivals.filter { $0 > score }.count
    }

    /// All tied competitors share the same outcome, even at a movement-band boundary.
    /// Use competition rank only; a tie crossing a boundary is not split.
    public static func destination(score: Int, among rivals: [Int], in league: League) -> League {
        let place = rank(score: score, among: rivals)
        return LeagueRules.league(after: place, in: league, version: .expanded, population: rivals.count + 1) ?? league
    }
}

/// V3 day ledger. It is persisted with the week and sole open attempt. A false
/// start, abandoned board or late finish is never replaced by another ranked board.
public struct ScoredLeagueDay: Codable, Hashable, Sendable {
    public struct Solve: Codable, Hashable, Sendable {
        public let attempt: LeagueScoring.Attempt
        public let score: Int
        public let elapsed: TimeInterval
        public let reference: LeagueScoring.Reference
        public let meaningfulMoves: Int?
    }

    public let day: DayKey
    public let league: League
    public let playerKey: UInt64
    public private(set) var startedSlots: Set<Int> = []
    public private(set) var solved: [Int: Solve] = [:]
    public private(set) var openAttempt: LeagueScoring.Attempt?
    public private(set) var openedAt: TimeInterval?

    public init(day: DayKey, league: League, playerKey: UInt64) {
        self.day = day
        self.league = league
        self.playerKey = playerKey
    }

    public var completedSlots: Set<Int> { Set(solved.keys) }
    public var descriptors: [LeagueScoring.Challenge] {
        LeagueScoring.challenges(on: day, league: league, completedSlots: completedSlots)
    }
    public var total: Int { LeagueScoring.dailyTotal(solved.values.map(\.score), in: league) }

    private func isOwnUTCDay(_ seconds: TimeInterval) -> Bool {
        guard seconds.isFinite, seconds >= 0, seconds <= 253_402_300_799 else { return false }
        return Int((seconds / 86_400).rounded(.down)) == day.dayNumber
    }

    public func available(_ challenge: LeagueScoring.Challenge) -> Bool {
        playerKey != 0 && descriptors.contains(challenge) && !startedSlots.contains(challenge.slot) && openAttempt == nil
    }

    @discardableResult
    public mutating func start(_ challenge: LeagueScoring.Challenge, at time: TimeInterval) -> LeagueScoring.Attempt? {
        guard isOwnUTCDay(time), available(challenge),
              let attempt = LeagueScoring.Attempt(day: day, league: league, challenge: challenge,
                                                 playerKey: playerKey, completedSlots: completedSlots) else { return nil }
        startedSlots.insert(challenge.slot)
        openAttempt = attempt
        openedAt = time
        return attempt
    }

    @discardableResult
    public mutating func abandon(_ expected: LeagueScoring.Attempt) -> Bool {
        guard expected == openAttempt else { return false }
        openAttempt = nil
        openedAt = nil
        return true
    }

    public func elapsed(_ expected: LeagueScoring.Attempt, at time: TimeInterval) -> TimeInterval? {
        guard expected == openAttempt, let openedAt, time.isFinite, time >= openedAt else { return nil }
        return time - openedAt
    }

    /// Re-evaluate the actual completed board and measured effort, not a claimed score.
    /// Time includes continuous elapsed and existing Undo penalties exactly once.
    @discardableResult
    public mutating func finish(_ expected: LeagueScoring.Attempt, session: GameSession, at time: TimeInterval) -> Solve? {
        guard isOwnUTCDay(time), expected == openAttempt, let wall = elapsed(expected, at: time),
              startedSlots.contains(expected.challenge.slot), solved[expected.challenge.slot] == nil,
              session.completed, session.hintsUsed == 0, session.checksUsed == 0,
              session.puzzle == expected.puzzle(), session.elapsed.isFinite, session.elapsed >= 0 else { return nil }
        let effective = max(1, wall, session.elapsed) + session.undoPenaltySeconds
        let reference = LeagueScoring.reference(for: session.puzzle)
        let moves = reference.moves == nil ? nil : session.meaningfulMovesMade
        let score = LeagueScoring.score(reference: reference, elapsed: effective, meaningfulMoves: moves)
        let result = Solve(attempt: expected, score: score, elapsed: effective, reference: reference, meaningfulMoves: moves)
        solved[expected.challenge.slot] = result
        openAttempt = nil
        openedAt = nil
        return result
    }
}
