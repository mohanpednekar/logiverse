import XCTest
@testable import PuzzleCore

final class DailyOrbitTests: XCTestCase {
    fileprivate struct Box {
        let minX, maxX, minY, maxY: Double
        func overlaps(_ o: Box) -> Bool { minX < o.maxX && o.minX < maxX && minY < o.maxY && o.minY < maxY }
    }

    /// From a small phone in display zoom to a tablet, with one-line names, long names, and names
    /// at the largest text size before accessibility sizes.
    private func eachOrbit(_ check: (DailyOrbit, _ planet: Double, _ sun: Double, _ names: [Double], String) -> Void) {
        for width in [280.0, 335, 350, 362, 390, 400, 420] {
            for names in [[16.0, 16, 16, 16, 16], [34, 16, 16, 34, 16], [34, 34, 34, 34, 34], [16, 50, 16, 16, 34], [50, 50, 50, 50, 50]] {
                for (planet, sun) in [(60.0, 80.0), (60, 100), (60, 110)] {
                    // The biggest body is only for rings with room for it.
                    if sun > 100, width < 345 { continue }
                    let orbit = DailyOrbit(width: width, planet: planet, sun: sun, cells: names.map { planet + 4 + $0 })
                    check(orbit, planet, sun, names, "\(width) wide, planet \(planet), names \(names)")
                }
            }
        }
    }

    func testNothingOverlapsOrLeavesTheOrbit() {
        eachOrbit { orbit, planet, sun, names, what in
            let half = DailyOrbit.nameWidth(in: orbit.width) / 2
            let discs = [(at: orbit.sun, radius: sun / 2)] + orbit.planets.map { (at: $0, radius: planet / 2) }
            let labels = orbit.planets.enumerated().map { i, p in
                Box(minX: p.x - half, maxX: p.x + half, minY: p.y + planet / 2 + 4, maxY: p.y + planet / 2 + 4 + names[i])
            }
            for (i, disc) in discs.enumerated() {
                let box = Box(minX: disc.at.x - disc.radius, maxX: disc.at.x + disc.radius,
                              minY: disc.at.y - disc.radius, maxY: disc.at.y + disc.radius)
                XCTAssertTrue(orbit.contains(box), "disc \(i) inside: \(what)")
                for (j, other) in discs.enumerated() where j > i {
                    let apart = hypot(disc.at.x - other.at.x, disc.at.y - other.at.y)
                    XCTAssertGreaterThan(apart, disc.radius + other.radius, "discs \(i) and \(j): \(what)")
                }
                for (j, label) in labels.enumerated() where j != i - 1 {
                    XCTAssertFalse(box.overlaps(label), "disc \(i) and name \(j): \(what)")
                }
            }
            for (i, label) in labels.enumerated() {
                XCTAssertTrue(orbit.contains(label), "name \(i) inside: \(what)")
                for (j, other) in labels.enumerated() where j > i {
                    XCTAssertFalse(label.overlaps(other), "names \(i) and \(j): \(what)")
                }
            }
        }
    }

    /// Every iPhone height, with short and long names: a taller page gets a bigger ring that still
    /// leaves room for the rest of Today, and nothing collides.
    func testTallScreensGetABiggerRing() throws {
        XCTAssertEqual(DailyOrbit.Fit(width: 335, room: 647), DailyOrbit.Fit(width: 335, room: 0), "an iPhone SE stays as it was")
        for (width, room) in [(335.0, 768.0), (350, 797), (353, 793), (362, 812), (390, 870), (400, 894)] {
            for sharing in [false, true] {
                try checkTallRing(width: width, room: room, sharing: sharing)
            }
        }
    }

    private func checkTallRing(width: Double, room: Double, sharing: Bool) throws {
        let fit = DailyOrbit.Fit(width: width, room: room, sharing: sharing)
        let body = try XCTUnwrap(fit.body), target = try XCTUnwrap(fit.height)
        XCTAssertGreaterThan(body, 100, "\(width)")
        for names in [[18.0, 18, 18, 18, 18], [18, 34, 34, 18, 34], [34, 34, 34, 34, 34], [50, 50, 50, 50, 50]] {
            let cells = names.map { fit.planet + 4 + $0 }
            let orbit = DailyOrbit(width: width, planet: fit.planet, sun: body, cells: cells, height: target)
            let low = DailyOrbit(width: width, planet: 60, sun: 80, cells: names.map { 64 + $0 })
            let what = "\(width) wide, names \(names), sharing \(sharing)"
            if !sharing { XCTAssertGreaterThan(orbit.height, low.height, what) }
            XCTAssertLessThan(orbit.height, room * 0.5, what)
            for (i, p) in orbit.planets.enumerated() {
                XCTAssertGreaterThan(hypot(p.x - orbit.sun.x, p.y - orbit.sun.y), (body + fit.planet) / 2, "\(what): planet \(i) clears the body")
            }
            let half = DailyOrbit.nameWidth(in: width) / 2
            XCTAssertGreaterThan(orbit.planets[1].x - half, orbit.sun.x + body / 2, "\(what): side names clear the body")
            XCTAssertGreaterThan(orbit.sun.y - body / 2, orbit.planets[0].y - fit.planet / 2 + cells[0], "\(what): so does the top name")
            XCTAssertGreaterThan(orbit.planets[2].y - fit.planet / 2, orbit.planets[1].y - fit.planet / 2 + cells[1], "\(what): names clear the planets below")
        }
    }

    /// Beside a cleared level's extras the ring takes less of a tall page, and still fits its names.
    func testTheRingMakesRoomForExtras() {
        for (width, room) in [(350.0, 797.0), (400, 894)] {
            let alone = DailyOrbit.Fit(width: width, room: room), sharing = DailyOrbit.Fit(width: width, room: room, sharing: true)
            func height(_ fit: DailyOrbit.Fit) -> Double {
                DailyOrbit(width: width, planet: fit.planet, sun: fit.body ?? 80, cells: Array(repeating: fit.planet + 22, count: 5),
                           height: fit.height).height
            }
            XCTAssertLessThan(height(sharing), height(alone) - 30)
        }
    }

    func testFiveAreBalancedLeftAndRight() {
        eachOrbit { orbit, _, _, _, what in
            let middle = orbit.width / 2, p = orbit.planets
            XCTAssertEqual(p.count, DailyChallenge.setSize, what)
            XCTAssertEqual(p[0].x, middle, accuracy: 0.001, what)
            XCTAssertEqual(orbit.sun.x, middle, accuracy: 0.001, what)
            for (right, left) in [(1, 4), (2, 3)] {
                XCTAssertEqual(p[right].x - middle, middle - p[left].x, accuracy: 0.001, what)
                XCTAssertEqual(p[right].y, p[left].y, accuracy: 0.001, what)
                XCTAssertGreaterThan(p[right].x, middle, "clockwise from the top: \(what)")
            }
        }
    }

    func testASmallPhoneKeepsTheOrbitShort() {
        // An iPhone SE's Today tab with default text: the orbit leaves room for the rest.
        let orbit = DailyOrbit(width: 335, planet: 60, sun: 80, cells: [82, 98, 82, 98, 82])
        XCTAssertLessThan(orbit.height, 272)
    }
}

final class CenteredLinesTests: XCTestCase {
    func testEighteenExtras() {
        XCTAssertEqual(CenteredLines.split(18, most: 5), [5, 5, 5, 3])
        XCTAssertEqual(CenteredLines.split(18, most: 4), [4, 4, 4, 4, 2])
    }

    func testTheLastLineIsNeverASingleOne() {
        XCTAssertEqual(CenteredLines.split(16, most: 5), [4, 4, 4, 4], "shorter lines first")
        XCTAssertEqual(CenteredLines.split(21, most: 5), [5, 5, 5, 4, 2], "else the line above gives one up")
        XCTAssertEqual(CenteredLines.split(17, most: 4), [4, 4, 4, 3, 2])
        for most in [4, 5] {
            for count in 1...40 {
                let split = CenteredLines.split(count, most: most)
                XCTAssertEqual(split.reduce(0, +), count, "\(count) in lines of \(most)")
                XCTAssertLessThanOrEqual(split.max() ?? 0, most)
                if count > 1 { XCTAssertGreaterThan(split.last ?? 0, 1, "\(count) in lines of \(most)") }
            }
        }
        XCTAssertEqual(CenteredLines.split(1, most: 5), [1])
        XCTAssertEqual(CenteredLines.split(0, most: 5), [])
    }
}

private extension DailyOrbit {
    func contains(_ box: DailyOrbitTests.Box) -> Bool {
        box.minX >= -0.01 && box.maxX <= width + 0.01 && box.minY >= -0.01 && box.maxY <= height + 0.01
    }
}
