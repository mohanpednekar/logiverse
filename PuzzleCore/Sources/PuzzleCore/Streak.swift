import Foundation

// Daily streaks: hard to lose by accident, rewarded with looks and content, never an edge.
//
// - Solving any one daily keeps a day alive.
// - A missed day can be repaired by solving that day's daily within the free archive window.
// - Freezes cover a missed day by themselves. One is earned for every 7 days in a row, and
//   they're never sold. Players start with 1 slot, and each milestone (7, 30, 100, 365
//   days) adds one, up to 5; a slot, once earned, stays.
// - Every 7 days in a row earns a key that opens one pack level.
//
// Everything is recomputed from the record of solves, so a late repair puts back a freeze
// that was spent on that day. The day boundary is the player's local midnight (`DayKey`).

public struct StreakRules: Codable, Hashable, Sendable {
    /// A daily counts if solved within this many days of its date, the day itself included.
    public var repairWindowDays: Int
    /// A freeze is earned for each run of this many days.
    public var freezeEveryDays: Int
    public var baseFreezeSlots: Int
    /// Streak lengths that earn a badge, a cosmetic and a freeze slot.
    public var milestones: [Int]
    /// A pack-level key is earned for each run of this many days.
    public var keyEveryDays: Int

    public static let standard = StreakRules(repairWindowDays: 7, freezeEveryDays: 7, baseFreezeSlots: 1,
                                             milestones: [7, 30, 100, 365], keyEveryDays: 7)
}

public struct StreakSummary: Hashable, Sendable {
    /// Days in the current run, counting only solved days (frozen days hold it).
    public var current = 0
    public var best = 0
    /// Freezes held now.
    public var freezes = 0
    /// How many freezes can be held now.
    public var freezeSlots = 0
    /// Days a freeze covered, oldest first.
    public var frozenDays: [DayKey] = []
    /// Pack-level keys earned over all time. Spent keys are the app's to subtract.
    public var keysEarned = 0
    /// Milestones reached at least once, ascending.
    public var milestonesReached: [Int] = []
    /// Every day that counted, oldest first: one star each in the player's sky.
    public var stars: [DayKey] = []
    /// Whether today already counts.
    public var todayDone = false
    /// Missed days that can still be repaired by solving them, newest first.
    public var repairable: [DayKey] = []

    public init() {}
}

public enum Streak {
    /// - Parameters:
    ///   - solves: each daily day that has been solved, mapped to the day it was first solved
    ///     (pass the day itself when that's unknown, as for older saves).
    ///   - earliest: the first day that has dailies (launch day). Earlier days are never offered
    ///     for repair, since there is nothing to solve.
    public static func summary(solves: [DayKey: DayKey], today: DayKey, rules: StreakRules = .standard,
                               earliest: DayKey? = nil) -> StreakSummary {
        var summary = StreakSummary()
        summary.freezeSlots = rules.baseFreezeSlots
        let counted = Set(solves.compactMap { day, solvedOn -> Int? in
            guard day <= today, day.days(to: solvedOn) < rules.repairWindowDays else { return nil }
            return day.dayNumber
        })
        let todayNumber = today.dayNumber
        summary.todayDone = counted.contains(todayNumber)
        // Days in the window that were missed and could still be solved in time.
        summary.repairable = (1..<max(1, rules.repairWindowDays)).map { today.offset(by: -$0) }
            .filter { day in !counted.contains(day.dayNumber) && day >= (earliest ?? day) }
        guard let first = counted.min() else { return summary }

        var reached = Set<Int>()
        for number in first...todayNumber {
            if counted.contains(number) {
                summary.current += 1
                summary.stars.append(DayKey(dayNumber: number))
                for milestone in rules.milestones where summary.current >= milestone && !reached.contains(milestone) {
                    reached.insert(milestone)
                    summary.freezeSlots += 1
                }
                if rules.freezeEveryDays > 0, summary.current % rules.freezeEveryDays == 0 {
                    summary.freezes = min(summary.freezeSlots, summary.freezes + 1)
                }
                if rules.keyEveryDays > 0, summary.current % rules.keyEveryDays == 0 {
                    summary.keysEarned += 1
                }
                summary.best = max(summary.best, summary.current)
            } else if number == todayNumber {
                // Today isn't over: the streak isn't broken yet.
                break
            } else if summary.current > 0, summary.freezes > 0 {
                summary.freezes -= 1
                summary.frozenDays.append(DayKey(dayNumber: number))
            } else {
                summary.current = 0
            }
        }
        summary.milestonesReached = reached.sorted()
        return summary
    }
}
