import XCTest
@testable import PuzzleCore

/// Map colouring, from the four colour problem.
final class MapColouringTests: XCTestCase {
    /// A 3×3 map: a ring of four regions around a centre square.
    ///   0 0 1
    ///   3 4 1
    ///   3 2 2
    private let ring = [0, 0, 1, 3, 4, 1, 3, 2, 2]

    func testBordersIgnoreCornersAndFollowSharedEdges() {
        let edges = MapColouring.borders(n: 3, layout: ring)
        XCTAssertEqual(edges[4], [0, 1, 2, 3])
        XCTAssertEqual(edges[0], [1, 3, 4])
        XCTAssertFalse(edges[0].contains(2))
        XCTAssertTrue(MapColouring.isWellFormedMap(n: 3, layout: ring))
        // A region in two pieces is not a map.
        XCTAssertFalse(MapColouring.isWellFormedMap(n: 3, layout: [0, 1, 0, 1, 1, 1, 1, 1, 1]))
    }

    func testCountsColouringsAndLogic() {
        let edges = MapColouring.borders(n: 3, layout: ring)
        // Centre red, two opposite regions blue: the other two can each be green or yellow,
        // and they don't touch, so four answers.
        XCTAssertEqual(MapColouring.countSolutions(borders: edges, colour: [2, 0, 2, 0, 1], limit: 10), 4)
        XCTAssertFalse(MapColouring.solvableByLogic(borders: edges, colour: [2, 0, 2, 0, 1]))
        // Colour the ring and the centre is left with one colour.
        XCTAssertEqual(MapColouring.countSolutions(borders: edges, colour: [2, 3, 2, 4, 0]), 1)
        XCTAssertTrue(MapColouring.solvableByLogic(borders: edges, colour: [2, 3, 2, 4, 0]))
        // Neighbours with one colour have no answer.
        XCTAssertEqual(MapColouring.countSolutions(borders: edges, colour: [1, 0, 0, 0, 1]), 0)
    }

    func testSolutionsColourWholeRegionsAndKeepNeighboursApart() {
        let good = [2, 2, 3, 4, 1, 3, 4, 2, 2]
        XCTAssertTrue(MapColouring.isValidSolution(n: 3, good, layout: ring))
        var split = good
        split[1] = 3 // region 0 in two colours
        XCTAssertFalse(MapColouring.isValidSolution(n: 3, split, layout: ring))
        var clash = good
        clash[4] = 2 // centre matches region 0
        XCTAssertFalse(MapColouring.isValidSolution(n: 3, clash, layout: ring))
    }

    func testGeneratedMapsAreUniqueAndGraded() {
        for difficulty in Difficulty.allCases {
            for seed in UInt64(0)...15 {
                let p = MapColouring.generate(difficulty: difficulty, seed: seed)
                let layout = try! XCTUnwrap(p.layout)
                XCTAssertEqual(p.size, MapColouring.shape(for: difficulty).n)
                XCTAssertEqual(MapColouring.regionCount(layout), MapColouring.shape(for: difficulty).regions)
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(difficulty) \(seed): \(PuzzleValidator.validate(p).issues)")
                let open = MapColouring.regionColours(p.givens.map { $0 ?? 0 }, layout: layout).filter { $0 == 0 }.count
                XCTAssertGreaterThan(open, 0)
            }
        }
    }

    func testPaintingARegionIsOneMoveAndCheckCountsRegions() throws {
        let p = PuzzleGenerator.generate(kind: .mapColouring, difficulty: .medium, seed: 4)
        var s = GameSession(puzzle: p)
        let open = try XCTUnwrap((0..<p.cellCount).first { p.givens[$0] == nil })
        let region = (0..<p.cellCount).filter { p.regions[$0] == p.regions[open] }
        let wrong = p.solution[open] % 4 + 1
        XCTAssertTrue(s.setRegion(of: open, to: wrong))
        XCTAssertTrue(region.allSatisfy { s.entries[$0] == wrong })
        // One undo takes the whole region back.
        s.undo()
        XCTAssertTrue(region.allSatisfy { s.entries[$0] == nil })
        s.setRegion(of: open, to: wrong)
        XCTAssertEqual(s.clearMistakes(), 1)
        XCTAssertTrue(region.allSatisfy { s.entries[$0] == nil })
        // Givens can't be repainted.
        let given = try XCTUnwrap((0..<p.cellCount).first { p.givens[$0] != nil })
        XCTAssertFalse(s.setRegion(of: given, to: 1))
    }

    func testMatchingNeighboursConflictAndPaintingEverythingSolves() throws {
        let p = PuzzleGenerator.generate(kind: .mapColouring, difficulty: .easy, seed: 2)
        var s = GameSession(puzzle: p)
        let n = p.size
        // Paint an open region the colour of a bordering given region.
        let pair = try XCTUnwrap((0..<p.cellCount).lazy.compactMap { i -> (Int, Int)? in
            guard p.givens[i] == nil else { return nil }
            return MapColouring.neighbours(i, n: n).first { p.givens[$0] != nil }.map { (i, $0) }
        }.first)
        s.setRegion(of: pair.0, to: p.givens[pair.1]!)
        XCTAssertTrue(s.conflicts.contains(pair.0))
        XCTAssertTrue(s.conflicts.contains(pair.1))
        // Now finish properly.
        for i in 0..<p.cellCount where p.givens[i] == nil { s.setRegion(of: i, to: p.solution[i]) }
        XCTAssertTrue(s.completed)
        XCTAssertTrue(s.conflicts.isEmpty)
    }

    func testHintsPointAtRegionsUntilTheMapIsDone() throws {
        for difficulty in Difficulty.allCases {
            let p = PuzzleGenerator.generate(kind: .mapColouring, difficulty: difficulty, seed: 3)
            var s = GameSession(puzzle: p)
            var steps = 0
            while !s.completed {
                let before = s.entries
                let hint = try XCTUnwrap(s.nextHint, "\(p.id) after \(steps) steps")
                XCTAssertEqual(s.entries, before, "a hint never paints")
                XCTAssertTrue(Set(hint.area).isSuperset(of: hint.focus))
                let cell = try XCTUnwrap(hint.focus.first { s.entries[$0] == nil && !s.isGiven($0) })
                s.setRegion(of: cell, to: p.solution[cell])
                steps += 1
                guard steps <= p.cellCount else { return XCTFail("\(p.id) never finished") }
            }
        }
    }
}
