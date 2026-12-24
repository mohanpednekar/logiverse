import Foundation

// The haptic vocabulary: the platform-neutral design of every vibration the game makes.
//
// App code never calls a platform haptic API. It names a semantic `HapticEvent`, and one
// central player per platform turns that event's `HapticSpec` into a vibration. That keeps
// the feel consistent, lets throttling and priority work in one place, and gives the
// Android port the same design to map onto its own APIs. See HAPTICS.md before adding or
// changing an event.

/// What just happened, in game terms. Raw values are stable identifiers shared with the
/// Android port; never rename them.
public enum HapticEvent: String, CaseIterable, Sendable {
    // Board input
    /// Focus moved to a cell (Sudoku and Futoshiki cell taps) or to a reward in the sky.
    case select
    /// A value was written into a cell (digit, sun or moon, nonogram fill).
    case place
    /// A value was removed from a cell (erase, tapping a value off, cycling back to empty).
    case clear
    /// A light annotation: a pencil note toggled, or a nonogram cell crossed out.
    case mark
    /// One cell changed during a nonogram drag stroke.
    case paint
    /// A move was taken back.
    case undo
    /// A hint pointed at the next step: where to look, then (second tap) which rule applies.
    case hint

    // Rule feedback (only when the player keeps conflict highlighting on)
    /// The move broke a rule.
    case conflict
    /// A row, column or box became full and rule-valid (for nonograms: its clue is satisfied).
    case lineComplete
    /// "Check for mistakes" found none.
    case checkClean
    /// "Check for mistakes" removed wrong entries.
    case mistakesRemoved

    // Celebration
    /// The puzzle is solved.
    case solved
    /// The solve earned the day's star for the streak: its five Lunar dailies are done.
    case streakExtended
    /// The puzzle is solved with a new best time.
    case personalBest

    // App chrome
    /// A mode or switch changed: notes, paint mode, pause, a setting.
    case toggle
    /// A primary action starts something: open a puzzle, next puzzle.
    case confirm
    /// An action throws progress away: restart, reset.
    case destructive

    // Reserved for features that don't exist yet. Use these rather than inventing new ones.
    /// Something new opens or is earned: the next daily level, a star system, an achievement.
    case unlock
    /// The player earns something: stars, coins, a badge, a purchase that went through.
    case reward

    // Move puzzles (added with peg solitaire and sowing)
    /// A piece moved: a peg jumped and took another, or a pit's seeds were sown.
    case move
    /// A move left nothing more to do and the puzzle isn't solved: no jump, or no sowing, left.
    case stuck

    // Starting a round (added with the multiplayer countdown)
    /// One second of the pre-round countdown passed: a gentle tick the player can count by.
    case countdownTick
    /// A timed round begins, the board opens and the clock runs: a countdown finished, or the
    /// player tapped Start on a league try.
    case countdownGo
    /// One second of a multiplayer round's clock passed. Fainter still than the countdown.
    case clockTick

    // Weekly leagues
    /// A settled week moved the player up a league (played when they acknowledge the result).
    case promoted
    /// A settled week dropped the player a league (played when they acknowledge the result).
    case relegated

    // Flights through space (a daily level cleared)
    /// The view lifts off from one body toward the next, and is felt all the way there.
    case launch
    /// The flight lands on its next body, or the player skipped to it.
    case arrive

    // The bigger solves. Each plays instead of `solved` for that one solve.
    /// The last unsolved level of a pack, or the last site on a planet.
    case packFinished
    /// A streak reached a milestone (30, 100, 365 days; at 7 the meteor shower leads).
    case milestone
    /// A week of streak stars joined into a constellation: a meteor shower crosses the screen.
    case meteorShower
    /// Three daily levels in a day (shown as a Nebula).
    case tierReward
    /// All five daily levels in a day (shown as a Supernova).
    case fullClear
    /// Seven tier rewards in a row (shown as a Galaxy).
    case tierRewardGroup
    /// Seven full clears in a row (shown as a Superbubble): the rarest solve there is.
    case fullClearGroup

    /// The last daily level is cleared: all five bodies come together, circle and join.
    case gather

    // The grander flights, higher up and the first time (see `FlightGrandeur`)
    /// A promotion into one of the top leagues lands: `promoted`, climbing higher.
    case promotedGrand
    /// A flight to one of the top daily levels, or the gathering of all five, lands.
    case arriveGrand
    /// The first flight to a level or league: the whole screen lifts into space, rushes away and
    /// the next one flies back in. Felt all the way there, like `launch`, only longer.
    case voyage

    public var spec: HapticSpec { HapticSpec.of(self) }

    /// The one event to play when an action produces several, e.g. a placement that also
    /// completes a line. Highest tier wins; two celebrations go by `celebrationOrder`; among
    /// other equals, the earliest in the list.
    public static func strongest<S: Sequence>(_ events: S) -> HapticEvent? where S.Element == HapticEvent {
        var best: HapticEvent?
        for event in events where best.map({ event.outranks($0) }) ?? true {
            best = event
        }
        return best
    }

    /// Every celebration, from the most everyday to the rarest. When one solve earns several
    /// rewards only the last of them here is felt, so they never play over each other.
    public static let celebrationOrder: [HapticEvent] = [
        .solved, .personalBest, .streakExtended, .unlock, .promoted, .arriveGrand, .promotedGrand, .packFinished, .tierReward,
        .milestone, .meteorShower, .fullClear, .tierRewardGroup, .fullClearGroup,
    ]

    private func outranks(_ other: HapticEvent) -> Bool {
        let tier = spec.tier, otherTier = other.spec.tier
        guard tier == otherTier else { return tier > otherTier }
        guard let rank = Self.celebrationOrder.firstIndex(of: self),
              let otherRank = Self.celebrationOrder.firstIndex(of: other) else { return false }
        return rank > otherRank
    }
}

/// How much an event matters. Higher tiers win over lower ones and briefly shield
/// themselves from them, so a celebration is never muddied by the tap that caused it.
public enum HapticTier: Int, Comparable, Sendable {
    /// Constant, tiny confirmations of touch.
    case ambient
    /// The result of a deliberate action.
    case feedback
    /// Information about the puzzle state the player should notice.
    case signal
    /// Rare moments worth feeling.
    case celebration

    public static func < (lhs: HapticTier, rhs: HapticTier) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum HapticImpact: String, Sendable {
    case light, medium, heavy, soft, rigid
}

public enum HapticNotification: String, Sendable {
    case success, warning, error
}

/// One beat of a custom pattern. `duration == 0` is a transient tap; anything longer is a
/// continuous buzz. Intensity and sharpness run from 0 to 1.
public struct HapticPulse: Hashable, Sendable {
    public let time: TimeInterval
    public let intensity: Double
    public let sharpness: Double
    public let duration: TimeInterval

    public init(at time: TimeInterval, intensity: Double, sharpness: Double, duration: TimeInterval = 0) {
        self.time = time
        self.intensity = intensity
        self.sharpness = sharpness
        self.duration = duration
    }
}

/// A vibration, described without any platform API. Prefer the system primitives
/// (selection, impact, notification): they feel native and follow system settings.
/// Use `custom` only where a primitive can't say it, and give it a primitive fallback
/// for hardware that can't play custom patterns.
public indirect enum HapticPattern: Hashable, Sendable {
    case selection
    case impact(HapticImpact, intensity: Double)
    case notification(HapticNotification)
    case custom([HapticPulse], fallback: HapticPattern)

    /// Length of the pattern in seconds (system primitives count as instantaneous).
    public var duration: TimeInterval {
        guard case .custom(let pulses, _) = self else { return 0 }
        return pulses.map { $0.time + $0.duration }.max() ?? 0
    }
}

extension HapticPattern {
    /// Progression changes strength and, for travel only, retimes the existing pattern
    /// to the same relative phase as the flight. No new event or overlapping celebration.
    public func scaled(for grandeur: FlightGrandeur, timeScale: Double = 1) -> HapticPattern {
        let timing = timeScale.isFinite ? max(0.25, min(timeScale, 2)) : 1
        switch self {
        case .selection, .notification: return self
        case .impact(let style, let intensity):
            return .impact(style, intensity: min(1, max(0, intensity * grandeur.hapticGain)))
        case .custom(let pulses, let fallback):
            return .custom(pulses.map {
                HapticPulse(at: $0.time * timing, intensity: min(1, max(0, $0.intensity * grandeur.hapticGain)),
                            sharpness: $0.sharpness, duration: $0.duration * timing)
            }, fallback: fallback.scaled(for: grandeur, timeScale: timing))
        }
    }
}

public struct HapticSpec: Hashable, Sendable {
    public let tier: HapticTier
    public let pattern: HapticPattern
    /// Played instead of `pattern` when the player asks for less motion.
    public let reducedPattern: HapticPattern
    /// The same event doesn't repeat faster than this, so a fast drag or rapid taps never buzz.
    public let minimumInterval: TimeInterval
    /// After playing, events of a lower tier are dropped for this long.
    public let hold: TimeInterval

    public init(tier: HapticTier, pattern: HapticPattern, reducedPattern: HapticPattern? = nil,
                minimumInterval: TimeInterval = 0.05, hold: TimeInterval = 0) {
        self.tier = tier
        self.pattern = pattern
        self.reducedPattern = reducedPattern ?? pattern
        self.minimumInterval = minimumInterval
        self.hold = hold
    }

    // The design. Change it here and in HAPTICS.md together.
    static func of(_ event: HapticEvent) -> HapticSpec {
        switch event {
        case .select:
            HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: 0.04)
        case .place:
            HapticSpec(tier: .feedback, pattern: .impact(.rigid, intensity: 0.6), minimumInterval: 0.04)
        case .clear:
            HapticSpec(tier: .feedback, pattern: .impact(.soft, intensity: 0.5), minimumInterval: 0.04)
        case .mark:
            HapticSpec(tier: .ambient, pattern: .impact(.soft, intensity: 0.35), minimumInterval: 0.04)
        case .paint:
            HapticSpec(tier: .ambient, pattern: .impact(.light, intensity: 0.4), minimumInterval: 0.03)
        case .undo:
            HapticSpec(tier: .feedback, pattern: .impact(.soft, intensity: 0.6), minimumInterval: 0.06)
        case .hint:
            HapticSpec(tier: .feedback,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.45, sharpness: 0.3),
                                         HapticPulse(at: 0.07, intensity: 0.7, sharpness: 0.6)],
                                        fallback: .impact(.medium, intensity: 0.6)),
                       minimumInterval: 0.15)
        case .conflict:
            HapticSpec(tier: .signal, pattern: .notification(.warning), minimumInterval: 0.25, hold: 0.2)
        case .lineComplete:
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.5, sharpness: 0.4),
                                         HapticPulse(at: 0.06, intensity: 0.85, sharpness: 0.7)],
                                        fallback: .impact(.medium, intensity: 0.9)),
                       minimumInterval: 0.12, hold: 0.12)
        case .checkClean:
            HapticSpec(tier: .signal, pattern: .notification(.success), minimumInterval: 0.3, hold: 0.3)
        case .mistakesRemoved:
            HapticSpec(tier: .signal, pattern: .notification(.error), minimumInterval: 0.3, hold: 0.3)
        case .solved:
            celebration(crescendo)
        case .streakExtended:
            // A warm double heartbeat: the streak is alive.
            celebration(crescendo + [HapticPulse(at: 0.62, intensity: 0.7, sharpness: 0.2),
                                     HapticPulse(at: 0.78, intensity: 0.9, sharpness: 0.2)])
        case .personalBest:
            // Two bright sparkles.
            celebration(crescendo + [HapticPulse(at: 0.62, intensity: 0.8, sharpness: 0.9),
                                     HapticPulse(at: 0.7, intensity: 1, sharpness: 1)])
        case .toggle:
            HapticSpec(tier: .ambient, pattern: .selection, minimumInterval: 0.05)
        case .confirm:
            HapticSpec(tier: .feedback, pattern: .impact(.medium, intensity: 0.7), minimumInterval: 0.2)
        case .destructive:
            HapticSpec(tier: .feedback, pattern: .impact(.heavy, intensity: 0.8), minimumInterval: 0.3)
        case .unlock:
            // A heavy latch gives, and a door swings open.
            celebration(crescendo + [HapticPulse(at: 0.64, intensity: 0.95, sharpness: 0.3),
                                     HapticPulse(at: 0.74, intensity: 0.35, sharpness: 0.2, duration: 0.16),
                                     HapticPulse(at: 0.90, intensity: 0.6, sharpness: 0.5, duration: 0.2)])
        case .packFinished:
            // The crescendo again, a step higher: a fanfare.
            celebration(crescendo + [HapticPulse(at: 0.60, intensity: 0.65, sharpness: 0.55),
                                     HapticPulse(at: 0.69, intensity: 0.85, sharpness: 0.75),
                                     HapticPulse(at: 0.78, intensity: 1, sharpness: 0.95),
                                     HapticPulse(at: 0.88, intensity: 0.7, sharpness: 0.3, duration: 0.42)])
        case .milestone:
            // Three heartbeats, each stronger than the last, and a long warm swell.
            celebration(crescendo + [HapticPulse(at: 0.62, intensity: 0.55, sharpness: 0.2),
                                     HapticPulse(at: 0.76, intensity: 0.7, sharpness: 0.2),
                                     HapticPulse(at: 1.02, intensity: 0.7, sharpness: 0.25),
                                     HapticPulse(at: 1.16, intensity: 0.85, sharpness: 0.25),
                                     HapticPulse(at: 1.42, intensity: 0.85, sharpness: 0.3),
                                     HapticPulse(at: 1.56, intensity: 1, sharpness: 0.3),
                                     HapticPulse(at: 1.64, intensity: 0.55, sharpness: 0.1, duration: 0.36)])
        case .meteorShower:
            celebration(crescendo + meteorTicks)
        case .tierReward:
            // Nebula: a cloud of light that glows up slowly and fades. No taps after the opening.
            celebration(crescendo + [HapticPulse(at: 0.60, intensity: 0.25, sharpness: 0.05, duration: 0.25),
                                     HapticPulse(at: 0.85, intensity: 0.55, sharpness: 0.12, duration: 0.35),
                                     HapticPulse(at: 1.20, intensity: 0.4, sharpness: 0.08, duration: 0.25),
                                     HapticPulse(at: 1.45, intensity: 0.2, sharpness: 0, duration: 0.2)])
        case .fullClear:
            // Supernova: the star falls in on itself, a held breath, then it blows apart.
            celebration(collapse + [HapticPulse(at: 0.72, intensity: 1, sharpness: 1),
                                    HapticPulse(at: 0.74, intensity: 1, sharpness: 0.4, duration: 0.36),
                                    HapticPulse(at: 1.10, intensity: 0.6, sharpness: 0.2, duration: 0.35),
                                    HapticPulse(at: 1.45, intensity: 0.3, sharpness: 0.1, duration: 0.4)])
        case .tierRewardGroup:
            // Galaxy: seven taps, one for each Nebula, wind in ever faster and turn into a swell.
            celebration(crescendo + [HapticPulse(at: 0.66, intensity: 0.35, sharpness: 0.3),
                                     HapticPulse(at: 0.88, intensity: 0.42, sharpness: 0.36),
                                     HapticPulse(at: 1.07, intensity: 0.5, sharpness: 0.42),
                                     HapticPulse(at: 1.23, intensity: 0.58, sharpness: 0.48),
                                     HapticPulse(at: 1.36, intensity: 0.67, sharpness: 0.54),
                                     HapticPulse(at: 1.46, intensity: 0.77, sharpness: 0.6),
                                     HapticPulse(at: 1.54, intensity: 0.9, sharpness: 0.66),
                                     HapticPulse(at: 1.62, intensity: 0.75, sharpness: 0.2, duration: 0.48),
                                     HapticPulse(at: 2.10, intensity: 0.35, sharpness: 0.05, duration: 0.35)])
        case .fullClearGroup:
            // Superbubble: a supernova that throws off seven bright sparks, then one last blast.
            celebration(collapse + [HapticPulse(at: 0.72, intensity: 1, sharpness: 1),
                                    HapticPulse(at: 0.74, intensity: 0.9, sharpness: 0.4, duration: 0.3),
                                    HapticPulse(at: 1.12, intensity: 0.55, sharpness: 1),
                                    HapticPulse(at: 1.28, intensity: 0.6, sharpness: 1),
                                    HapticPulse(at: 1.42, intensity: 0.65, sharpness: 1),
                                    HapticPulse(at: 1.54, intensity: 0.7, sharpness: 1),
                                    HapticPulse(at: 1.65, intensity: 0.75, sharpness: 1),
                                    HapticPulse(at: 1.75, intensity: 0.8, sharpness: 1),
                                    HapticPulse(at: 1.84, intensity: 0.85, sharpness: 1),
                                    HapticPulse(at: 2.02, intensity: 1, sharpness: 0.6),
                                    HapticPulse(at: 2.04, intensity: 0.85, sharpness: 0.3, duration: 0.45),
                                    HapticPulse(at: 2.49, intensity: 0.4, sharpness: 0.1, duration: 0.4)])
        case .reward:
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.5, sharpness: 0.9),
                                         HapticPulse(at: 0.05, intensity: 0.65, sharpness: 0.9),
                                         HapticPulse(at: 0.1, intensity: 0.8, sharpness: 1)],
                                        fallback: .impact(.light, intensity: 1)),
                       reducedPattern: .impact(.light, intensity: 1), minimumInterval: 0.1, hold: 0.15)
        case .move:
            // Lift and land: a firm tap, then a softer one as the piece settles.
            HapticSpec(tier: .feedback,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.7, sharpness: 0.7),
                                         HapticPulse(at: 0.08, intensity: 0.45, sharpness: 0.3)],
                                        fallback: .impact(.rigid, intensity: 0.7)),
                       minimumInterval: 0.08)
        case .stuck:
            // Two soft taps falling away: the opposite of a line completing.
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.75, sharpness: 0.35),
                                         HapticPulse(at: 0.12, intensity: 0.4, sharpness: 0.15)],
                                        fallback: .impact(.soft, intensity: 0.9)),
                       minimumInterval: 0.3, hold: 0.2)
        case .countdownTick:
            // Gentle and even, like a clock, and softer than any gameplay touch: the player
            // counts along without it competing with the board.
            HapticSpec(tier: .ambient, pattern: .impact(.soft, intensity: 0.25), minimumInterval: 0.5)
        case .countdownGo:
            // A starting gun: one sharp, full tap with a short tail, unlike any tick before it.
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 1, sharpness: 0.9),
                                         HapticPulse(at: 0.03, intensity: 0.6, sharpness: 0.4, duration: 0.15)],
                                        fallback: .impact(.rigid, intensity: 1)),
                       reducedPattern: .impact(.rigid, intensity: 1), minimumInterval: 1, hold: 0.3)
        case .clockTick:
            // Plays under the player's own moves all round long, so it is the faintest event
            // there is and never shields anything.
            HapticSpec(tier: .ambient, pattern: .impact(.soft, intensity: 0.2), minimumInterval: 0.5)
        case .promoted:
            // A climb: four taps rising in strength and brightness, then a warm swell. It plays as
            // the promotion flight lands, so the flight itself is its long opening.
            celebration([HapticPulse(at: 0, intensity: 0.4, sharpness: 0.3),
                         HapticPulse(at: 0.08, intensity: 0.55, sharpness: 0.5),
                         HapticPulse(at: 0.16, intensity: 0.75, sharpness: 0.7),
                         HapticPulse(at: 0.24, intensity: 1, sharpness: 0.95),
                         HapticPulse(at: 0.34, intensity: 0.6, sharpness: 0.2, duration: 0.3)])
        case .relegated:
            // A drop: two soft taps sinking away, gentler than a warning. It's news, not a mistake.
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.6, sharpness: 0.3),
                                         HapticPulse(at: 0.16, intensity: 0.35, sharpness: 0.1, duration: 0.15)],
                                        fallback: .impact(.soft, intensity: 0.8)),
                       minimumInterval: 1, hold: 0.3)
        case .launch:
            journey(travel)
        case .voyage:
            journey(voyageRumble)
        case .promotedGrand:
            // `promoted`, climbing two steps higher, then a swell with a second crest.
            celebration([HapticPulse(at: 0, intensity: 0.35, sharpness: 0.3),
                         HapticPulse(at: 0.08, intensity: 0.5, sharpness: 0.45),
                         HapticPulse(at: 0.16, intensity: 0.65, sharpness: 0.6),
                         HapticPulse(at: 0.24, intensity: 0.8, sharpness: 0.75),
                         HapticPulse(at: 0.32, intensity: 0.9, sharpness: 0.85),
                         HapticPulse(at: 0.40, intensity: 1, sharpness: 1),
                         HapticPulse(at: 0.50, intensity: 0.7, sharpness: 0.25, duration: 0.35),
                         HapticPulse(at: 0.90, intensity: 0.55, sharpness: 0.15, duration: 0.3)])
        case .arriveGrand:
            // Touchdown, then the arrival rolls on: a deep thud, a swell, and a second, wider one.
            celebration([HapticPulse(at: 0, intensity: 0.9, sharpness: 0.25),
                         HapticPulse(at: 0.05, intensity: 0.35, sharpness: 0.1, duration: 0.25),
                         HapticPulse(at: 0.36, intensity: 0.55, sharpness: 0.3),
                         HapticPulse(at: 0.44, intensity: 0.7, sharpness: 0.35, duration: 0.4),
                         HapticPulse(at: 0.92, intensity: 0.45, sharpness: 0.15, duration: 0.3)])
        case .gather:
            journey(gathering)
        case .arrive:
            // Touchdown: a deep thud that settles.
            HapticSpec(tier: .signal,
                       pattern: .custom([HapticPulse(at: 0, intensity: 0.8, sharpness: 0.25),
                                         HapticPulse(at: 0.05, intensity: 0.3, sharpness: 0.1, duration: 0.2)],
                                        fallback: .impact(.heavy, intensity: 0.7)),
                       reducedPattern: .impact(.medium, intensity: 0.6), minimumInterval: 0.5, hold: 0.15)
        }
    }

    /// A celebration: felt in full, or as one success tap with Reduce Motion. It shields itself
    /// for as long as it lasts, so nothing smaller plays over it.
    private static func celebration(_ pulses: [HapticPulse]) -> HapticSpec {
        let pattern = HapticPattern.custom(pulses, fallback: .notification(.success))
        return HapticSpec(tier: .celebration, pattern: pattern, reducedPattern: .notification(.success),
                          minimumInterval: 1, hold: max(0.8, pattern.duration + 0.1))
    }

    /// A flight's own haptic, from lift-off until just before `arrive` lands it. With Reduce
    /// Motion nothing moves, so only a soft tap marks the start.
    private static func journey(_ pulses: [HapticPulse]) -> HapticSpec {
        let pattern = HapticPattern.custom(pulses, fallback: .impact(.soft, intensity: 0.6))
        return HapticSpec(tier: .signal, pattern: pattern, reducedPattern: .impact(.soft, intensity: 0.4),
                          minimumInterval: 1, hold: 0.2)
    }

    /// `launch`, read off `FlightPath` so the hand always agrees with the eye: a tap as the body
    /// lifts, a rumble as strong as the stars are fast, a bump as the old body sweeps past the
    /// camera, and quiet once the stars settle, so the arrival stands out.
    private static let travel: [HapticPulse] =
        (rumble(over: FlightPath.duration) + [HapticPulse(at: FlightPath.passing * FlightPath.duration, intensity: 0.8, sharpness: 0.4)])
        .sorted { $0.time < $1.time }

    /// `voyage`: the same rumble, slower, with a swell as the screen tips back into space and a
    /// bump as it vanishes into the distance.
    private static let voyageRumble: [HapticPulse] = {
        let d = FlightPath.journeyDuration
        return (rumble(over: d) + [HapticPulse(at: 0.22 * d, intensity: 0.45, sharpness: 0.2),
                                   HapticPulse(at: 0.46 * d, intensity: 0.85, sharpness: 0.45)])
            .sorted { $0.time < $1.time }
    }()

    /// A tap at lift-off, then a rumble as strong as the stars are fast, over a flight of `seconds`.
    private static func rumble(over seconds: TimeInterval) -> [HapticPulse] {
        let start = 0.06, end = 0.72, steps = 12
        let step = (end - start) / Double(steps)
        let fastest = FlightPath.speed(at: (start + end) / 2)
        var pulses = [HapticPulse(at: 0, intensity: 0.5, sharpness: 0.2)]
        for i in 0..<steps {
            let from = start + Double(i) * step
            let pace = FlightPath.speed(at: from + step / 2) / fastest
            pulses.append(HapticPulse(at: from * seconds, intensity: 0.08 + 0.42 * pace,
                                      sharpness: 0.08 + 0.22 * pace, duration: step * seconds))
        }
        return pulses
    }

    /// `gather`, in step with `FlightPath.companion`: a swell as the four bodies come out and a
    /// beat for each while they circle. The landing marks their joining.
    private static let gathering: [HapticPulse] = {
        func at(_ p: Double) -> TimeInterval { p * FlightPath.duration }
        return [
            HapticPulse(at: 0, intensity: 0.5, sharpness: 0.2),
            HapticPulse(at: at(0.18), intensity: 0.2, sharpness: 0.1, duration: at(0.12)),
            HapticPulse(at: at(0.30), intensity: 0.35, sharpness: 0.15, duration: at(0.12)),
            HapticPulse(at: at(0.46), intensity: 0.45, sharpness: 0.3),
            HapticPulse(at: at(0.54), intensity: 0.55, sharpness: 0.35),
            HapticPulse(at: at(0.62), intensity: 0.65, sharpness: 0.4),
            HapticPulse(at: at(0.70), intensity: 0.75, sharpness: 0.45),
        ]
    }()

    /// A crisp, light tick as each meteor crosses the middle of the screen; the longer its tail,
    /// the firmer. Those that fall together share one.
    private static let meteorTicks: [HapticPulse] = {
        var ticks: [HapticPulse] = []
        for meteor in MeteorShower.meteors.sorted(by: { $0.delay < $1.delay }) {
            let time = meteor.delay + MeteorShower.crossing / 2
            guard time >= 0.62, time - (ticks.last?.time ?? 0) >= 0.08 else { continue }
            ticks.append(HapticPulse(at: time, intensity: 0.35 + 2.5 * (meteor.length - 0.08), sharpness: 0.9))
        }
        return ticks
    }()

    /// Taps that crowd together and brighten: a star falling in on itself.
    private static let collapse: [HapticPulse] = [
        HapticPulse(at: 0, intensity: 0.35, sharpness: 0.2),
        HapticPulse(at: 0.15, intensity: 0.4, sharpness: 0.3),
        HapticPulse(at: 0.28, intensity: 0.46, sharpness: 0.4),
        HapticPulse(at: 0.38, intensity: 0.52, sharpness: 0.5),
        HapticPulse(at: 0.46, intensity: 0.58, sharpness: 0.6),
        HapticPulse(at: 0.52, intensity: 0.65, sharpness: 0.7),
    ]

    /// Three rising taps that settle into a warm swell: the shared opening of every solve.
    private static let crescendo: [HapticPulse] = [
        HapticPulse(at: 0, intensity: 0.45, sharpness: 0.35),
        HapticPulse(at: 0.09, intensity: 0.65, sharpness: 0.5),
        HapticPulse(at: 0.18, intensity: 0.9, sharpness: 0.7),
        HapticPulse(at: 0.28, intensity: 0.55, sharpness: 0.2, duration: 0.25),
    ]
}

/// Decides whether an event may play now: drops rapid repeats of the same event and
/// lower-tier events while a stronger one is still being felt. Pure, so it can be tested.
public struct HapticGate: Sendable {
    private var lastPlayed: [HapticEvent: TimeInterval] = [:]
    private var shieldTier: HapticTier?
    private var shieldUntil: TimeInterval = 0

    public init() {}

    public mutating func admit(_ event: HapticEvent, at now: TimeInterval, spec suppliedSpec: HapticSpec? = nil) -> Bool {
        let spec = suppliedSpec ?? event.spec
        if let tier = shieldTier, now < shieldUntil, spec.tier < tier { return false }
        if let last = lastPlayed[event], now - last < spec.minimumInterval { return false }
        lastPlayed[event] = now
        if spec.hold > 0, shieldTier.map({ now >= shieldUntil || spec.tier >= $0 }) ?? true {
            shieldTier = spec.tier
            shieldUntil = now + spec.hold
        }
        return true
    }

    /// Drops the shield: the event that raised it was cut short, so what follows is free to play.
    public mutating func release() {
        shieldTier = nil
        shieldUntil = 0
    }
}
