import XCTest
@testable import PuzzleCore

final class FlightPathTests: XCTestCase {
    private let steps = (0...100).map { Double($0) / 100 }

    func testAFlightStartsAndEndsInPlace() {
        XCTAssertEqual(FlightPath.departing(at: 0).home, 1)
        XCTAssertEqual(FlightPath.departing(at: 0).opacity, 1)
        XCTAssertEqual(FlightPath.departing(at: 1).opacity, 0)
        XCTAssertEqual(FlightPath.arriving(at: 0).opacity, 0)
        XCTAssertEqual(FlightPath.arriving(at: 1).home, 1)
        XCTAssertEqual(FlightPath.arriving(at: 1).opacity, 1)
        XCTAssertEqual(FlightPath.gathering(at: 0).home, 1)
        XCTAssertEqual(FlightPath.gathering(at: 1).home, 1)
        XCTAssertEqual(FlightPath.companion(2, of: 4, at: 1).opacity, 0)
        for p in [0.0, 1] {
            XCTAssertEqual(FlightPath.cover(at: p), 0, "the screen behind shows at \(p)")
            XCTAssertEqual(FlightPath.words(at: p), 0)
        }
    }

    func testTheScreenBehindChangesUnseen() {
        XCTAssertEqual(FlightPath.cover(at: FlightPath.hidden), 1)
        XCTAssertLessThan(FlightPath.departing(at: FlightPath.hidden).home, 0.01)
    }

    func testNothingJumps() {
        for (a, b) in zip(steps, steps.dropFirst()) {
            for (was, now) in [(FlightPath.departing(at: a), FlightPath.departing(at: b)), (FlightPath.arriving(at: a), FlightPath.arriving(at: b)),
                               (FlightPath.gathering(at: a), FlightPath.gathering(at: b)),
                               (FlightPath.companion(1, of: 4, at: a), FlightPath.companion(1, of: 4, at: b))] {
                XCTAssertEqual(was.home, now.home, accuracy: 0.15, "home at \(b)")
                XCTAssertEqual(was.opacity, now.opacity, accuracy: 0.2, "opacity at \(b)")
                XCTAssertEqual(was.x, now.x, accuracy: 0.08, "x at \(b)")
                XCTAssertGreaterThan(now.scale, 0, "a body never turns inside out")
            }
            XCTAssertGreaterThanOrEqual(FlightPath.travelled(at: b), FlightPath.travelled(at: a), "stars only come closer")
        }
    }
}

extension FlightPathTests {
    /// A flight that waits for a tap stops at `held`: everything must be at rest there.
    func testEverythingIsAtRestOnArrival() {
        let h = FlightPath.held
        XCTAssertEqual(FlightPath.speed(at: h), 0, accuracy: 0.001, "the stars have stopped")
        XCTAssertEqual(FlightPath.travelled(at: h), FlightPath.travelled(at: 1), accuracy: 0.001)
        XCTAssertEqual(FlightPath.arriving(at: h).scale, FlightPath.arriving(at: h - 0.02).scale, accuracy: 0.001)
        XCTAssertEqual(FlightPath.arriving(at: h).home, 0, "it hasn't gone home yet")
        XCTAssertEqual(FlightPath.departing(at: h).opacity, 0, "the old body is gone")
        XCTAssertEqual(FlightPath.words(at: h), 1)
        XCTAssertEqual(FlightPath.cover(at: h), 1)
        let circling = FlightPath.companion(1, of: 4, at: h), before = FlightPath.companion(1, of: 4, at: h - 0.02)
        XCTAssertEqual(circling.opacity, 1)
        XCTAssertEqual(circling.x, before.x, accuracy: 0.001, "the others have stopped circling")
    }

    func testAJourneyCarriesTheWholeScreenAwayAndBack() {
        XCTAssertEqual(FlightPath.screen(at: 0), FlightPath.ScreenPose())
        XCTAssertEqual(FlightPath.screen(at: 1).scale, 1, accuracy: 0.001)
        XCTAssertEqual(FlightPath.screen(at: 1).opacity, 1)
        XCTAssertEqual(FlightPath.screen(at: 1).tilt, 0, accuracy: 0.001)
        XCTAssertEqual(FlightPath.screen(at: FlightPath.hidden).opacity, 0, "gone before the screen changes")
        XCTAssertEqual(FlightPath.screen(at: FlightPath.held).opacity, 0, "and away while the flight waits")
        XCTAssertLessThan(FlightPath.screen(at: 0.3).scale, 0.6)
        XCTAssertGreaterThan(FlightPath.screen(at: 0.3).tilt, 20)
        for (a, b) in zip(steps, steps.dropFirst()) {
            let was = FlightPath.screen(at: a), now = FlightPath.screen(at: b)
            XCTAssertEqual(was.scale, now.scale, accuracy: 0.15, "scale at \(b)")
            XCTAssertEqual(was.opacity, now.opacity, accuracy: 0.35, "opacity at \(b)")
            XCTAssertEqual(was.tilt, now.tilt, accuracy: 4, "tilt at \(b)")
            XCTAssertGreaterThan(now.scale, 0)
        }
    }

    func testHigherStepsAreGrander() {
        XCTAssertEqual(FlightGrandeur(step: 0, of: 9).level, 0)
        XCTAssertEqual(FlightGrandeur(step: 8, of: 9).level, 1)
        XCTAssertEqual(FlightGrandeur(step: 0, of: 1).level, 1, "a single step is the top")
        let steps = (0..<9).map { FlightGrandeur(step: $0, of: 9) }
        for (low, high) in zip(steps, steps.dropFirst()) {
            XCTAssertLessThanOrEqual(low.stars, high.stars)
            XCTAssertLessThanOrEqual(low.glow, high.glow)
            XCTAssertLessThanOrEqual(low.arrivalHalo, high.arrivalHalo)
            XCTAssertLessThanOrEqual(low.rings, high.rings)
            XCTAssertLessThanOrEqual(low.rays, high.rays)
        }
        XCTAssertEqual(FlightGrandeur.quiet.rings, 0)
        XCTAssertEqual(FlightGrandeur.quiet.rays, 0)
        XCTAssertEqual(FlightGrandeur(1).rings, 3)
        XCTAssertFalse(FlightGrandeur(0.4).isGrand)
        XCTAssertTrue(FlightGrandeur(0.5).isGrand)
    }
    func testProgressionProfileUsesDifficultyRankAndJourneyWithBoundedIntensity() {
        let profiles = [
            Difficulty.allCases.map(FlightGrandeur.difficulty),
            League.allCases.map(FlightGrandeur.league),
            League.allCases.map(FlightGrandeur.promotion),
            (0..<5).map { FlightGrandeur.traverse(system: $0, of: 5) } + [.voyageComplete],
            (0..<10).map { FlightGrandeur.nextVoyage(completed: $0) }
        ]
        for profile in profiles {
            for value in profile {
                XCTAssertTrue((0...1).contains(value.level))
                XCTAssertTrue((0...0.38).contains(value.arrivalHalo))
                XCTAssertTrue((24...90).contains(value.confettiCount))
                XCTAssertLessThanOrEqual(value.confettiSeconds, 4.6 + 0.001)
                XCTAssertTrue((0...1).contains(value.hapticGain))
                XCTAssertTrue((0...1).contains(value.musicGain(approaching: false)))
                XCTAssertTrue((0...1).contains(value.musicGain(approaching: true)))
                XCTAssertLessThanOrEqual(value.musicGain(approaching: false), value.musicGain(approaching: true))
                XCTAssertEqual(value.duration(journey: true, reduceMotion: true), FlightPath.reducedDuration)
                XCTAssertEqual(value.duration(journey: false, reduceMotion: true), FlightPath.reducedDuration)
                XCTAssertLessThanOrEqual(value.duration(journey: true, reduceMotion: false), FlightPath.journeyDuration + 0.001)
            }
            for (low, high) in zip(profile, profile.dropFirst()) {
                XCTAssertLessThanOrEqual(low.level, high.level)
                XCTAssertLessThanOrEqual(low.duration(journey: false, reduceMotion: false), high.duration(journey: false, reduceMotion: false))
                XCTAssertLessThanOrEqual(low.duration(journey: true, reduceMotion: false), high.duration(journey: true, reduceMotion: false))
                XCTAssertLessThanOrEqual(low.confettiCount, high.confettiCount)
                XCTAssertLessThanOrEqual(low.confettiSeconds, high.confettiSeconds)
                XCTAssertLessThanOrEqual(low.hapticGain, high.hapticGain)
                XCTAssertLessThanOrEqual(low.musicGain(approaching: false), high.musicGain(approaching: false))
                XCTAssertLessThanOrEqual(low.musicGain(approaching: true), high.musicGain(approaching: true))
            }
        }
        XCTAssertEqual(FlightGrandeur(.nan), .quiet)
        XCTAssertEqual(FlightGrandeur(-4), .quiet)
        XCTAssertEqual(FlightGrandeur(4), .voyageComplete)
    }

    func testFlightHapticsRetimedToArrivalAndBounded() throws {
        for event in [HapticEvent.launch, .gather, .voyage] {
            for grandeur in [FlightGrandeur.quiet, FlightGrandeur(0.5), .voyageComplete] {
                let journey = event == .voyage
                let base = journey ? FlightPath.journeyDuration : FlightPath.duration
                let duration = grandeur.duration(journey: journey, reduceMotion: false)
                let pattern = event.spec.pattern.scaled(for: grandeur, timeScale: duration / base)
                guard case let .custom(pulses, _) = pattern else { return XCTFail("Missing travel pulses") }
                XCTAssertLessThanOrEqual(pattern.duration, duration * FlightPath.held + 0.001)
                XCTAssertTrue(pulses.allSatisfy { (0...1).contains($0.intensity) && (0...1).contains($0.sharpness) && $0.time >= 0 })
                XCTAssertEqual(pattern.duration, event.spec.pattern.duration * duration / base, accuracy: 0.001)
            }
        }
        XCTAssertEqual(HapticEvent.solved.spec.pattern.scaled(for: .voyageComplete), HapticEvent.solved.spec.pattern)
        XCTAssertNotEqual(HapticEvent.solved.spec.pattern.scaled(for: .quiet), HapticEvent.solved.spec.pattern)
    }

}

final class NextLevelTests: XCTestCase {
    private func next(_ level: Difficulty, open: [Difficulty], cleared: Set<Difficulty>) -> Difficulty? {
        DailyChallenge.next(after: level, open: open, cleared: cleared.contains)
    }

    func testTheLadderLeadsUpThenEnds() {
        XCTAssertEqual(next(.beginner, open: [.beginner, .easy], cleared: [.beginner]), .easy)
        XCTAssertEqual(next(.medium, open: [.beginner, .easy, .medium, .hard], cleared: [.beginner, .easy, .medium]), .hard)
        XCTAssertNil(next(.expert, open: Difficulty.allCases, cleared: Set(Difficulty.allCases)))
        // A player who mastered lower levels can finish at the top with some left below.
        XCTAssertNil(next(.expert, open: Difficulty.allCases, cleared: [.expert]))
    }

    func testClearedLevelsAreSkipped() {
        // Solar was done first, so Lunar leads on to Stellar.
        XCTAssertEqual(next(.beginner, open: [.beginner, .easy, .medium], cleared: [.beginner, .easy]), .medium)
        // Nothing left above: back to what is still to clear.
        XCTAssertEqual(next(.easy, open: [.beginner, .easy], cleared: [.easy]), .beginner)
        XCTAssertNil(next(.beginner, open: Difficulty.allCases, cleared: Set(Difficulty.allCases)))
    }
}
