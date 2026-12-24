import XCTest
@testable import PuzzleCore

final class HapticVocabularyTests: XCTestCase {
    func testEveryPatternIsWellFormed() {
        for event in HapticEvent.allCases {
            let spec = event.spec
            for pattern in [spec.pattern, spec.reducedPattern] {
                assertWellFormed(pattern, event)
            }
            XCTAssertGreaterThan(spec.minimumInterval, 0, "\(event) needs a repeat limit")
            XCTAssertGreaterThanOrEqual(spec.hold, 0, "\(event)")
        }
    }

    private func assertWellFormed(_ pattern: HapticPattern, _ event: HapticEvent) {
        switch pattern {
        case .selection, .notification:
            break
        case .impact(_, let intensity):
            XCTAssertTrue((0...1).contains(intensity), "\(event) impact intensity \(intensity)")
        case .custom(let pulses, let fallback):
            XCTAssertFalse(pulses.isEmpty, "\(event)")
            XCTAssertEqual(pulses.map(\.time), pulses.map(\.time).sorted(), "\(event) pulses must be in time order")
            for p in pulses {
                XCTAssertTrue((0...1).contains(p.intensity) && (0...1).contains(p.sharpness), "\(event) pulse \(p)")
                XCTAssertGreaterThanOrEqual(p.duration, 0, "\(event)")
            }
            // Haptics confirm what the player did; they must never outlast the moment. Only a
            // celebration, or a flight that is on screen all the while, may run long.
            let limit: TimeInterval = event.spec.tier == .celebration ? 3 : [.launch, .gather].contains(event) ? FlightPath.duration
                : event == .voyage ? FlightPath.journeyDuration : 0.6
            XCTAssertLessThanOrEqual(pattern.duration, limit, "\(event) is too long")
            if case .custom = fallback { XCTFail("\(event) fallback must be a system primitive") }
            assertWellFormed(fallback, event)
        }
    }

    func testTiersFollowTheDesign() {
        // Frequent touches stay quiet; the rare moments carry the weight.
        for e in [HapticEvent.select, .mark, .paint, .toggle, .countdownTick, .clockTick] { XCTAssertEqual(e.spec.tier, .ambient, "\(e)") }
        for e in [HapticEvent.place, .clear, .undo, .hint, .confirm, .destructive, .move] {
            XCTAssertEqual(e.spec.tier, .feedback, "\(e)")
        }
        for e in [HapticEvent.conflict, .lineComplete, .checkClean, .mistakesRemoved, .reward, .stuck, .countdownGo, .relegated, .launch, .gather, .arrive, .voyage] {
            XCTAssertEqual(e.spec.tier, .signal, "\(e)")
        }
        for e in HapticEvent.celebrationOrder {
            XCTAssertEqual(e.spec.tier, .celebration, "\(e)")
            // Reduce Motion gets a single, short confirmation instead of the long pattern.
            XCTAssertEqual(e.spec.reducedPattern.duration, 0, "\(e)")
        }
    }

    func testRawValuesAreStable() {
        // Shared with the Android port and HAPTICS.md: renaming breaks both.
        XCTAssertEqual(HapticEvent.allCases.map(\.rawValue), [
            "select", "place", "clear", "mark", "paint", "undo", "hint",
            "conflict", "lineComplete", "checkClean", "mistakesRemoved",
            "solved", "streakExtended", "personalBest",
            "toggle", "confirm", "destructive",
            "unlock", "reward",
            "move", "stuck",
            "countdownTick", "countdownGo", "clockTick",
            "promoted", "relegated",
            "launch", "arrive",
            "packFinished", "milestone", "meteorShower",
            "tierReward", "fullClear", "tierRewardGroup", "fullClearGroup",
            "gather",
            "promotedGrand", "arriveGrand", "voyage",
        ])
    }

    func testStrongestPicksTheHighestTierThenTheFirst() {
        XCTAssertEqual(HapticEvent.strongest([.place, .lineComplete]), .lineComplete)
        XCTAssertEqual(HapticEvent.strongest([.place, .conflict, .lineComplete]), .conflict)
        XCTAssertEqual(HapticEvent.strongest([.personalBest, .solved]), .personalBest)
        XCTAssertEqual(HapticEvent.strongest([.mark, .place]), .place)
        XCTAssertNil(HapticEvent.strongest([]))
    }

    func testTheRarestCelebrationIsFeltWhateverTheOrder() {
        XCTAssertEqual(HapticEvent.strongest([.solved, .personalBest, .streakExtended]), .streakExtended)
        XCTAssertEqual(HapticEvent.strongest([.fullClearGroup, .fullClear, .solved]), .fullClearGroup)
        XCTAssertEqual(HapticEvent.strongest([.milestone, .unlock, .meteorShower]), .meteorShower)
    }
}

final class CelebrationTests: XCTestCase {
    private func pulses(_ event: HapticEvent) -> [HapticPulse] {
        guard case .custom(let pulses, _) = event.spec.pattern else { return [] }
        return pulses
    }

    func testEveryCelebrationHasARankAndItsOwnPattern() {
        XCTAssertEqual(Set(HapticEvent.celebrationOrder), Set(HapticEvent.allCases.filter { $0.spec.tier == .celebration }))
        XCTAssertEqual(HapticEvent.celebrationOrder.count, Set(HapticEvent.celebrationOrder.map(\.spec.pattern)).count,
                       "no two celebrations feel the same")
    }

    func testBigCelebrationsAreClearlyBiggerThanSmallOnes() {
        let small: [HapticEvent] = [.solved, .personalBest, .streakExtended]
        let middle: [HapticEvent] = [.unlock, .packFinished]
        let big: [HapticEvent] = [.tierReward, .milestone, .meteorShower, .fullClear, .tierRewardGroup, .fullClearGroup]
        func lengths(_ events: [HapticEvent]) -> [TimeInterval] { events.map(\.spec.pattern.duration) }
        XCTAssertLessThan(lengths(small).max()!, lengths(middle).min()!)
        XCTAssertLessThan(lengths(middle).max()!, lengths(big).min()!)
        // A week of either reward outdoes the day's own.
        XCTAssertGreaterThan(HapticEvent.tierRewardGroup.spec.pattern.duration, HapticEvent.tierReward.spec.pattern.duration)
        XCTAssertGreaterThan(HapticEvent.fullClearGroup.spec.pattern.duration, HapticEvent.fullClear.spec.pattern.duration)
    }

    func testACelebrationShieldsItselfForItsWholeLength() {
        for event in HapticEvent.celebrationOrder {
            XCTAssertGreaterThan(event.spec.hold, event.spec.pattern.duration, "\(event)")
        }
    }

    func testContinuousPulsesNeverOverlap() {
        for event in HapticEvent.allCases {
            let long = pulses(event).filter { $0.duration > 0 }
            for (a, b) in zip(long, long.dropFirst()) {
                XCTAssertLessThanOrEqual(a.time + a.duration, b.time + 0.001, "\(event) at \(b.time)")
            }
        }
    }

    func testTheFlightIsFeltAsItMoves() throws {
        let flight = pulses(.launch)
        let rumble = flight.filter { $0.duration > 0 }
        let peak = try XCTUnwrap(rumble.max { $0.intensity < $1.intensity })
        // Strongest while the stars are fastest, and over before the landing.
        XCTAssertEqual((peak.time + peak.duration / 2) / FlightPath.duration, 0.39, accuracy: 0.06)
        // Quiet by the arrival, so it stands out.
        XCTAssertLessThanOrEqual(HapticEvent.launch.spec.pattern.duration, FlightPath.duration * FlightPath.held + 0.001)
        XCTAssertLessThanOrEqual(HapticEvent.voyage.spec.pattern.duration, FlightPath.journeyDuration * FlightPath.held + 0.001)
        XCTAssertGreaterThan(HapticEvent.voyage.spec.pattern.duration, HapticEvent.launch.spec.pattern.duration, "the first flight is the longer one")
        XCTAssertTrue(flight.contains { $0.duration == 0 && $0.time == FlightPath.passing * FlightPath.duration })
        XCTAssertGreaterThan(FlightPath.departing(at: FlightPath.passing).opacity, 0, "the body is still in sight as it passes")
        XCTAssertLessThanOrEqual(HapticEvent.gather.spec.pattern.duration, FlightPath.duration * FlightPath.held + 0.001)
    }

    func testMeteorsTickAsTheyCrossTheScreen() {
        let ticks = pulses(.meteorShower).filter { $0.time >= 0.62 }
        XCTAssertGreaterThanOrEqual(ticks.count, 7)
        let crossings = MeteorShower.meteors.map { $0.delay + MeteorShower.crossing / 2 }
        for tick in ticks { XCTAssertTrue(crossings.contains(tick.time), "\(tick.time)") }
    }
}

final class CountdownHapticTests: XCTestCase {
    func testClockTicksAreSofterThanAnyGameplayHaptic() {
        guard case .impact(_, let tick) = HapticEvent.countdownTick.spec.pattern,
              case .impact(_, let playTick) = HapticEvent.clockTick.spec.pattern else {
            return XCTFail("clock ticks are plain impacts")
        }
        XCTAssertLessThanOrEqual(playTick, tick, "ticks during play are no stronger than the countdown")
        let gameplay: [HapticEvent] = [.select, .place, .clear, .mark, .paint, .undo, .hint, .move]
        for event in gameplay {
            switch event.spec.pattern {
            case .impact(_, let intensity): XCTAssertLessThan(tick, intensity, "\(event)")
            case .custom(let pulses, _): XCTAssertLessThan(tick, pulses.map(\.intensity).min() ?? 1, "\(event)")
            case .selection, .notification: break // System ticks; the soft impact sits below them.
            }
        }
    }
}

final class HapticGateTests: XCTestCase {
    func testACountdownTicksEverySecondThenGoes() {
        var gate = HapticGate()
        for second in 0..<10 {
            XCTAssertTrue(gate.admit(.countdownTick, at: Double(second)), "tick \(second)")
        }
        XCTAssertTrue(gate.admit(.countdownGo, at: 10))
        // The go stands out: a stray tick right after it is dropped.
        XCTAssertFalse(gate.admit(.countdownTick, at: 10.1))
    }

    func testRapidRepeatsAreDropped() {
        var gate = HapticGate()
        XCTAssertTrue(gate.admit(.paint, at: 0))
        XCTAssertFalse(gate.admit(.paint, at: 0.01))
        XCTAssertTrue(gate.admit(.paint, at: 0.05))
        // Different events have their own limits.
        XCTAssertTrue(gate.admit(.place, at: 0.051))
    }

    func testCelebrationShieldsLowerTiersThenLetsGo() {
        var gate = HapticGate()
        XCTAssertTrue(gate.admit(.solved, at: 10))
        XCTAssertFalse(gate.admit(.place, at: 10.1))
        XCTAssertFalse(gate.admit(.lineComplete, at: 10.2))
        XCTAssertTrue(gate.admit(.personalBest, at: 10.3), "an equal tier is never shielded")
        XCTAssertTrue(gate.admit(.place, at: 12))
    }

    func testStrongerEventsCutThroughWeakerShields() {
        var gate = HapticGate()
        XCTAssertTrue(gate.admit(.lineComplete, at: 0))
        XCTAssertFalse(gate.admit(.select, at: 0.05))
        XCTAssertTrue(gate.admit(.solved, at: 0.06))
        // The weaker event's later hold doesn't shorten the celebration's shield.
        XCTAssertFalse(gate.admit(.conflict, at: 0.5))
    }

    func testReleasingLetsTheNextHapticThrough() {
        var gate = HapticGate()
        XCTAssertTrue(gate.admit(.fullClearGroup, at: 0))
        XCTAssertFalse(gate.admit(.confirm, at: 0.5))
        gate.release()
        XCTAssertTrue(gate.admit(.confirm, at: 0.6))
    }
}

final class CompletedGroupTests: XCTestCase {
    private let sudokuSolution = [
        5, 3, 4, 6, 7, 8, 9, 1, 2,
        6, 7, 2, 1, 9, 5, 3, 4, 8,
        1, 9, 8, 3, 4, 2, 5, 6, 7,
        8, 5, 9, 7, 6, 1, 4, 2, 3,
        4, 2, 6, 8, 5, 3, 7, 9, 1,
        7, 1, 3, 9, 2, 4, 8, 5, 6,
        9, 6, 1, 5, 3, 7, 2, 8, 4,
        2, 8, 7, 4, 1, 9, 6, 3, 5,
        3, 4, 5, 2, 8, 6, 1, 7, 9,
    ]

    func testSudokuRowColumnAndBoxComplete() {
        let p = Puzzle(kind: .sudoku, difficulty: .easy, seed: 1, size: 9,
                       givens: Array(repeating: nil, count: 81), solution: sudokuSolution)
        XCTAssertEqual(Rules.groups(of: p).count, 27)
        var s = GameSession(puzzle: p)
        XCTAssertTrue(s.completedGroups.isEmpty)
        for c in 0..<9 { s.set(c, to: sudokuSolution[c]) }
        XCTAssertEqual(s.completedGroups, [0], "row 1")
        for cell in [9, 10, 11, 18, 19, 20] { s.set(cell, to: sudokuSolution[cell]) }
        XCTAssertEqual(s.completedGroups, [0, 18], "row 1 and box 1")
        // A duplicate breaks the row even though it is full.
        s.set(1, to: 5)
        XCTAssertFalse(s.completedGroups.contains(0))
    }

    func testNonogramLineCompletesWhenItsClueIsSatisfied() {
        // 2×2 picture: top row filled, bottom row empty.
        let p = Puzzle(kind: .nonogram, difficulty: .easy, seed: 1, size: 2,
                       givens: [nil, nil, nil, nil], solution: [1, 1, 0, 0],
                       rowClues: [[2], []], columnClues: [[1], [1]])
        var s = GameSession(puzzle: p)
        // An empty row with no clue is satisfied from the start.
        XCTAssertEqual(s.completedGroups, [1])
        s.set(0, to: 1)
        XCTAssertEqual(s.completedGroups, [1, 2])
        s.set(1, to: 1)
        XCTAssertEqual(s.completedGroups, [0, 1, 2, 3])
    }
}
