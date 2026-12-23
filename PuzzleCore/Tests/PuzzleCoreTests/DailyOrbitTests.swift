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

private extension DailyOrbit {
    func contains(_ box: DailyOrbitTests.Box) -> Bool {
        box.minX >= -0.01 && box.maxX <= width + 0.01 && box.minY >= -0.01 && box.maxY <= height + 0.01
    }
}
