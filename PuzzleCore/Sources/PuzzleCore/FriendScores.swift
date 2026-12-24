import Foundation

/// The scores friends compare. Everything here is what the player actually did: aided solves
/// never count, so nobody can buy or borrow a place.
public enum FriendScores {
    /// The time a typical player needs for a whole free daily level, per level. Daily sets
    /// differ between players, so each solve is measured against its own puzzle's usual time
    /// and the average pace is turned back into seconds with this.
    static func referenceSeconds(_ tier: Difficulty) -> Double {
        switch tier {
        case .beginner: 300
        case .easy: 600
        case .medium: 900
        case .hard: 1200
        case .expert: 1500
        }
    }

    /// Dates travel with daily scores as the score's context, so friends are compared day by day.
    public static func context(for day: DayKey) -> Int { day.year * 10_000 + day.month * 100 + day.day }
}

/// The times of recent daily solves, kept until a level is complete and can be scored. Saved by
/// the app apart from progress: losing it only loses a leaderboard entry.
public struct DailyTimeLog: Codable, Hashable, Sendable {
    public struct Entry: Codable, Hashable, Sendable {
        public var seconds: Double
        public var typical: Double
        public var aided: Bool
    }

    /// Keyed by day context and level, then puzzle kind.
    private var levels: [String: [String: Entry]] = [:]
    static let keptLevels = 60

    public init() {}

    /// A restarted puzzle has been seen before with its hints and time wiped, so it can no
    /// longer score.
    public mutating func disqualify(day: DayKey, tier: Difficulty, kind: PuzzleKind) {
        let key = "\(FriendScores.context(for: day))-\(tier.rawValue)"
        var level = levels[key] ?? [:]
        guard level[kind.rawValue] == nil else { return }
        level[kind.rawValue] = Entry(seconds: 0, typical: 1, aided: true)
        levels[key] = level
    }

    /// Records a finished daily puzzle. Returns the level's score once every puzzle of the
    /// player's set has been solved unaided, and nil until then. Only the first solve of a
    /// puzzle counts.
    public mutating func record(day: DayKey, tier: Difficulty, kind: PuzzleKind, seconds: Double,
                                typical: Double, aided: Bool, set: [PuzzleKind]) -> Int? {
        let key = "\(FriendScores.context(for: day))-\(tier.rawValue)"
        var level = levels[key] ?? [:]
        guard level[kind.rawValue] == nil, set.contains(kind),
              seconds.isFinite, seconds >= 0, typical.isFinite, typical > 0 else { return nil }
        level[kind.rawValue] = Entry(seconds: seconds, typical: typical, aided: aided)
        levels[key] = level
        while levels.count > Self.keptLevels, let oldest = levels.keys.min() { levels[oldest] = nil }
        let entries = set.compactMap { level[$0.rawValue] }
        guard !set.isEmpty, entries.count == set.count, entries.allSatisfy({ !$0.aided }) else { return nil }
        let pace = entries.reduce(0) { $0 + $1.seconds / $1.typical } / Double(entries.count)
        return Int(min(86_399, max(1, (pace * FriendScores.referenceSeconds(tier)).rounded())))
    }
}
