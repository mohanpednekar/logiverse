import XCTest
@testable import PuzzleCore

final class SkyMapTests: XCTestCase {
    private let d = DayKey(year: 2027, month: 1, day: 1)

    private func sky(_ offsets: [Int], nebulae: [Int] = [], supernovae: [Int] = []) -> PublicSky {
        PublicSky(stars: offsets.map { d.offset(by: $0) }, nebulae: nebulae.map { d.offset(by: $0) },
                  supernovae: supernovae.map { d.offset(by: $0) })
    }

    func testFullClearGroupUsesSuperbubbleName() {
        XCTAssertEqual(DailyRewards.fullClearGroup, "Superbubble")
        XCTAssertEqual(DailyRewards.fullClearGroupPlural, "Superbubbles")
    }

    func testStarsStayPutAsTheConstellationGrows() throws {
        let full = SkyMap(sky(Array(0..<7)))
        for count in 1..<7 {
            let today = d.offset(by: count - 1)
            let map = SkyMap(sky(Array(0..<count)), today: today)
            for i in 0..<count {
                XCTAssertEqual(map.position(of: d.offset(by: i)), full.position(of: d.offset(by: i)))
            }
            XCTAssertTrue(map.constellations.isEmpty)
            XCTAssertEqual(map.upcoming.count, 7 - count)
            XCTAssertEqual(map.upcoming.first, full.position(of: d.offset(by: count)), "the ring is where the next star lands")
        }
        XCTAssertEqual(full.constellations.count, 1)
        XCTAssertEqual(full.constellations[0].days, (0..<7).map { d.offset(by: $0) })
        XCTAssertTrue(full.upcoming.isEmpty, "another player's sky marks nothing")
    }

    func testTheNextStarLandsInItsRing() {
        // Today not cleared yet, a run just finished, a broken run and an empty sky.
        let cases: [(PublicSky, DayKey)] = [
            (sky([0, 1, 2]), d.offset(by: 3)), (sky(Array(0..<7)), d.offset(by: 6)), (sky([0, 1]), d.offset(by: 9)), (sky([]), d),
        ]
        for (before, today) in cases {
            let ring = SkyMap(before, today: today).upcoming.first
            let next = before.stars.last == today ? today.offset(by: 1) : today
            let after = SkyMap(PublicSky(stars: before.stars + [next], nebulae: [], supernovae: []), today: next)
            XCTAssertNotNil(ring)
            XCTAssertEqual(ring, after.position(of: next))
        }
    }

    func testEveryRewardHasAPlaceWithinReach() {
        let sample = PublicSky.sample(days: 800, endingOn: d)
        XCTAssertEqual(sample.stars.count, 800)
        XCTAssertFalse(sample.nebulae.isEmpty || sample.supernovae.isEmpty)
        XCTAssertTrue(Set(sample.supernovae).isSubset(of: sample.nebulae))
        let map = SkyMap(sample)
        XCTAssertEqual(map.constellations.count, 800 / 7)
        for day in map.days {
            guard let p = map.position(of: day) else { return XCTFail("\(day) has no place") }
            XCTAssertGreaterThan(p.length, SkyCamera.travels.upperBound + 1, "never close enough to fly past")
            XCTAssertLessThan(p.length, 10)
        }
        // A reward without a star that counted still shows.
        let late = SkyMap(sky([], nebulae: [3], supernovae: [3]))
        XCTAssertNotNil(late.position(of: d.offset(by: 3)))
        XCTAssertNotNil(late.nebulaCenter(of: d.offset(by: 3)))
    }

    func testConstellationsReadAsConstellations() {
        for week in 0..<200 {
            let points = SkyMap.shape(seed: Seeds.combine(9, UInt64(week)))
            XCTAssertEqual(points.count, 7)
            for (a, b) in zip(points, points.dropFirst()) {
                let flat = SkyPoint(a.x - b.x, a.y - b.y, 0).length
                XCTAssertTrue((0.49...0.96).contains(flat))
            }
        }
        // A season of weeks lands all over the sky, never on top of each other.
        let map = SkyMap(sky(Array(0..<(7 * 13))))
        for (i, a) in map.constellations.enumerated() {
            for b in map.constellations[..<i] {
                let cosine = a.center.dot(b.center) / a.center.length / b.center.length
                XCTAssertLessThan(cosine, cos(30 * Double.pi / 180))
            }
        }
    }

    /// A sphere, not a cylinder: every direction gets its share, the poles included, and no part
    /// of the sky stays empty.
    func testTheSkyFillsEvenlyInEveryDirection() {
        for (weeks, share) in [(52, 0.3), (520, 0.06)] {
            let outs = (0..<weeks).map { SkyMap.frame(for: d.offset(by: $0 * 7)).out }
            for axis in [SkyPoint(1, 0, 0), SkyPoint(0, 1, 0), SkyPoint(0, 0, 1)] {
                // On a sphere, the cap beyond 0.8 along any axis is a tenth of the whole.
                for side in [1.0, -1.0] {
                    let cap = outs.filter { $0.dot(axis) * side > 0.8 }.count
                    XCTAssertEqual(Double(cap) / Double(weeks), 0.1, accuracy: 0.05, "\(weeks) weeks along \(axis)")
                    let half = outs.filter { $0.dot(axis) * side > 0 }.count
                    XCTAssertEqual(Double(half) / Double(weeks), 0.5, accuracy: share)
                }
            }
        }
        // After a year, nowhere is far from a constellation.
        let year = (0..<52).map { SkyMap.frame(for: d.offset(by: $0 * 7)).out }
        var rng = SeededRandom(seed: 7)
        for _ in 0..<2000 {
            let anywhere = SkyFrame(yaw: rng.unit() * 2 * .pi, height: rng.unit() * 2 - 1).out
            let nearest = year.map { $0.dot(anywhere) }.max() ?? -1
            XCTAssertGreaterThan(nearest, cos(32 * Double.pi / 180))
        }
    }

    func testTheMeteorShowerFadesOverAWeek() {
        let stars = sky(Array(0..<7))
        let strengths = (6..<15).map { SkyMap(stars, today: d.offset(by: $0)).meteorShower }
        XCTAssertEqual(strengths[0], 1)
        XCTAssertEqual(strengths, strengths.sorted(by: >))
        XCTAssertGreaterThan(strengths[6], 0)
        XCTAssertEqual(strengths[7], 0)
        XCTAssertEqual(SkyMap(sky([0, 1]), today: d.offset(by: 1)).meteorShower, 0)
        XCTAssertEqual(SkyMap(stars).meteorShower, 0)
    }

    func testSevenInARowFormAGalaxyAndAStarburst() throws {
        let week = Array(0..<7)
        XCTAssertTrue(SkyMap(sky(week, nebulae: Array(0..<6))).galaxies.isEmpty)
        XCTAssertTrue(SkyMap(sky(Array(0..<8), nebulae: [0, 1, 2, 3, 5, 6, 7])).galaxies.isEmpty, "a gap starts again")
        let map = SkyMap(sky(week, nebulae: week, supernovae: week))
        XCTAssertEqual(map.galaxies.map(\.days), [week.map { d.offset(by: $0) }])
        XCTAssertEqual(map.starbursts.map(\.days), [week.map { d.offset(by: $0) }])
        XCTAssertEqual(SkyMap(sky(Array(0..<21), nebulae: Array(0..<21))).galaxies.count, 3)
        for (landmark, target) in [(map.galaxies[0], SkyMap.Target.galaxy(0)), (map.starbursts[0], .starburst(0))] {
            XCTAssertEqual(landmark.point(0, 0, 0), landmark.center)
            for rim in [landmark.point(1, 0, 0), landmark.point(0, 1, 0), landmark.point(0, 0, 1)] {
                XCTAssertEqual((rim - landmark.center).length, SkyMap.Landmark.radius, accuracy: 1e-9)
                XCTAssertGreaterThan(rim.length, SkyCamera.travels.upperBound + 1, "never close enough to fly past")
            }
            let lens = SkyCamera(lookingAt: landmark.center, travel: 2.6).lens(width: 390, height: 844)
            XCTAssertEqual(map.target(atX: 195, y: 422, through: lens), target)
        }
    }

    /// Every way a run of rewards can line up with the weeks of stars, over a season.
    func testGalaxiesAndStarburstsHangClearOfConstellations() {
        for shift in 0..<7 {
            let all = Array(0..<70), run = Array(shift..<(shift + 63))
            let map = SkyMap(sky(all, nebulae: run, supernovae: run))
            XCTAssertEqual(map.galaxies.count, 9)
            for landmark in map.galaxies + map.starbursts {
                for constellation in map.constellations {
                    let a = landmark.center, b = constellation.center
                    XCTAssertLessThan(a.dot(b) / a.length / b.length, cos(8 * Double.pi / 180))
                }
            }
        }
    }

    func testCompletingAGroupIsNoticedOnlyOnItsLastDay() {
        let days = (0..<7).map { d.offset(by: $0) }
        XCTAssertTrue(DailyRewards.completesGroup(days[6], among: Set(days)))
        XCTAssertTrue(DailyRewards.completesGroup(days[3], among: Set(days)), "mending the gap finishes it too")
        XCTAssertFalse(DailyRewards.completesGroup(days[5], among: Set(days.prefix(6))))
        XCTAssertFalse(DailyRewards.completesGroup(d.offset(by: 7), among: Set(days + [d.offset(by: 7)])))
        XCTAssertFalse(DailyRewards.completesGroup(d.offset(by: 9), among: Set(days)), "a day that earned nothing")
    }

    func testTheSampleSkyHasEverythingFromTwoWeeks() {
        for days in [14, 31, 45] {
            let sample = PublicSky.sample(days: days, endingOn: d)
            XCTAssertFalse(sample.galaxies.isEmpty, "\(days)")
            XCTAssertFalse(sample.starbursts.isEmpty, "\(days)")
        }
    }

    func testATouchFindsTheNearestReward() throws {
        let map = SkyMap(sky(Array(0..<7), supernovae: [4]))
        for i in 0..<7 {
            let day = d.offset(by: i)
            let lens = SkyCamera(lookingAt: try XCTUnwrap(map.position(of: day)), travel: 1.6).lens(width: 390, height: 844)
            XCTAssertEqual(map.day(atX: 195, y: 422, through: lens), day)
        }
        let away = SkyCamera(lookingAt: map.home * -1).lens(width: 390, height: 844)
        XCTAssertNil(map.day(atX: 195, y: 422, through: away))
    }
}

final class SkyCameraTests: XCTestCase {
    func testLookingAtAPointPutsItInTheMiddle() throws {
        for travel in [-3.0, 0, 3] {
            let p = SkyPoint(3, -2, -5)
            let spot = try XCTUnwrap(SkyCamera(lookingAt: p, travel: travel).lens(width: 390, height: 844).spot(p))
            XCTAssertEqual(spot.x, 195, accuracy: 1e-6)
            XCTAssertEqual(spot.y, 422, accuracy: 1e-6)
        }
        XCTAssertNil(SkyCamera().lens(width: 390, height: 844).spot(SkyPoint(0, 0, -5)), "behind the viewer")
    }

    func testTheSkyFollowsTheFinger() throws {
        let p = SkyPoint(0, 0, 6), focal = SkyCamera.focal(width: 390, height: 844)
        let camera = SkyCamera().dragged(dx: 40, dy: 25, focal: focal)
        let spot = try XCTUnwrap(camera.lens(width: 390, height: 844).spot(p))
        XCTAssertEqual(spot.x, 235, accuracy: 1)
        XCTAssertEqual(spot.y, 447, accuracy: 1)
    }

    func testTravellingBringsNearThingsUpFaster() throws {
        func growth(_ z: Double) throws -> Double {
            let p = SkyPoint(0, 0, z)
            let still = try XCTUnwrap(SkyCamera().lens(width: 390, height: 844).spot(p)).scale
            return try XCTUnwrap(SkyCamera().pinched(by: 2).lens(width: 390, height: 844).spot(p)).scale / still
        }
        XCTAssertGreaterThan(try growth(6), try growth(9))
        XCTAssertGreaterThan(try growth(9), 1)
    }

    func testTheCameraStaysInBounds() {
        var camera = SkyCamera(travel: 50)
        XCTAssertEqual(camera.travel, SkyCamera.travels.upperBound)
        XCTAssertEqual(camera.pinched(by: 0).travel, SkyCamera.travels.lowerBound)
        camera.travel = -50
        XCTAssertEqual(camera.travel, SkyCamera.travels.lowerBound)
    }

    private func assertClose(_ a: SkyPoint, _ b: SkyPoint, _ message: String = "", line: UInt = #line) {
        XCTAssertLessThan((a - b).length, 1e-6, message, line: line)
    }

    func testDraggingLooksStraightUpAndOnOverTheTop() {
        let focal = SkyCamera.focal(width: 390, height: 844)
        let start = SkyCamera(yaw: 0.7)
        var camera = start
        // Forty drags down the screen make one whole loop.
        for step in 1...40 {
            camera = camera.dragged(dx: 0, dy: focal * .pi / 20, focal: focal)
            if step == 10 { assertClose(camera.forward, SkyPoint(0, 1, 0), "straight up") }
            if step == 30 { assertClose(camera.forward, SkyPoint(0, -1, 0), "straight down") }
        }
        assertClose(camera.forward, start.forward, "and back round")
        assertClose(camera.up, start.up)
    }

    /// The sky keeps up with the finger wherever the view points: nothing sticks at a pole.
    func testTheSkyFollowsTheFingerEverywhere() throws {
        let focal = SkyCamera.focal(width: 390, height: 844)
        for pitch in [-Double.pi / 2, -1.2, 0, 0.6, 1.5, Double.pi / 2] {
            let camera = SkyCamera(yaw: 2, pitch: pitch), p = camera.forward * 6
            let spot = try XCTUnwrap(camera.dragged(dx: 40, dy: 25, focal: focal).lens(width: 390, height: 844).spot(p))
            XCTAssertEqual(spot.x, 235, accuracy: 1)
            XCTAssertEqual(spot.y, 447, accuracy: 1)
        }
    }

    func testAnyViewCanFlyToAnyPoint() throws {
        var rng = SeededRandom(seed: 11)
        var camera = SkyCamera()
        for _ in 0..<200 {
            camera = camera.turned(right: rng.unit() * 6 - 3, up: rng.unit() * 6 - 3)
            XCTAssertEqual(camera.forward.length, 1, accuracy: 1e-9)
            XCTAssertEqual(camera.forward.dot(camera.up), 0, accuracy: 1e-9)
            let p = SkyFrame(yaw: rng.unit() * 6, height: rng.unit() * 2 - 1).out * 7
            let there = camera.facing(p, travel: 1)
            assertClose(there.forward, p * (1.0 / 7))
            let spot = try XCTUnwrap(there.lens(width: 390, height: 844).spot(p))
            XCTAssertEqual(spot.x, 195, accuracy: 1e-6)
            // A flight ends where it was going, however the two views lean.
            let other = SkyCamera(lookingAt: p).turned(right: rng.unit(), up: rng.unit())
            let nearly = camera.moved(toward: other, 1 - 1e-9)
            assertClose(nearly.forward, other.forward)
            assertClose(nearly.up, other.up)
        }
        let straightUp = SkyCamera().facing(SkyPoint(0, 5, 0), travel: 0)
        assertClose(straightUp.forward, SkyPoint(0, 1, 0))
        assertClose(SkyCamera().facing(SkyPoint(0, 0, -5), travel: 0).forward, SkyPoint(0, 0, -1), "straight behind")
    }

    func testFlyingArrivesTheShortWayRoundAndCoastingStops() {
        let from = SkyCamera(yaw: 3), to = SkyCamera(yaw: -3, pitch: 0.4, travel: 1)
        let flight = SkyMotion.fly(from: from, to: to, at: 100, seconds: 1)
        XCTAssertEqual(flight.camera(at: 99), from)
        let landed = flight.camera(at: 101)
        XCTAssertEqual(landed, to)
        XCTAssertLessThan(flight.camera(at: 100.5).forward.z, -0.9, "across the back, not the whole way round")

        let coast = SkyMotion.coast(SkyCamera(), dx: -500, dy: 0, focal: 400, at: 0)
        XCTAssertGreaterThan(coast.camera(at: 0.5).forward.x, 0)
        XCTAssertGreaterThan(coast.camera(at: 1).forward.x, coast.camera(at: 0.5).forward.x)
        XCTAssertEqual(coast.camera(at: 5), coast.camera(at: 50))
        XCTAssertEqual(SkyMotion.rest(to).camera(at: 7), to)
    }
}

final class SharedSkyTests: XCTestCase {
    func testASharedSkyComesBackAsItWas() throws {
        let sky = PublicSky.sample(days: 40, endingOn: DayKey(year: 2027, month: 3, day: 1))
        XCTAssertEqual(PublicSky(shared: try JSONEncoder().encode(sky)), sky)
    }

    func testAnythingImplausibleIsRefused() throws {
        func data(_ days: [DayKey]) throws -> Data {
            try JSONEncoder().encode(PublicSky(stars: days, nebulae: [], supernovae: []))
        }
        let day = DayKey(year: 2027, month: 3, day: 1)
        XCTAssertNil(PublicSky(shared: Data("junk".utf8)))
        XCTAssertEqual(PublicSky(shared: try data([day, day]))?.stars, [day])
        XCTAssertNil(PublicSky(shared: try data([DayKey(year: 2027, month: 13, day: 1)])))
        XCTAssertNil(PublicSky(shared: try data([DayKey(year: 1, month: 1, day: 1)])))
        XCTAssertNil(PublicSky(shared: try data((0..<3661).map { day.offset(by: $0) })))
    }
}
