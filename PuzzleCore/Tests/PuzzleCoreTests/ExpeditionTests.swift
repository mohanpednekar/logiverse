import XCTest
@testable import PuzzleCore

final class ExpeditionTests: XCTestCase {
    func testEveryPuzzleTypeHasOnePlanetOnTheMap() {
        let kinds = Expedition.kinds
        XCTAssertEqual(Set(kinds), Set(PuzzleKind.releasedKindsV1), "every type needs a home system")
        XCTAssertEqual(kinds.count, PuzzleKind.releasedKindsV1.count, "no type may sit in two systems")
        XCTAssertEqual(Set(Expedition.systems.map(\.id)).count, Expedition.systems.count)
        XCTAssertEqual(Expedition.totalSites, kinds.count * Expedition.siteDifficulties.count)
    }

    func testPlanetsSitOnTheMapAndApartFromEachOther() {
        let points = Expedition.kinds.map { ($0, Expedition.position(of: $0)) }
        for (kind, p) in points {
            XCTAssertTrue((40...(Expedition.mapWidth - 40)).contains(p.x), "\(kind) x \(p.x)")
            XCTAssertTrue((40...(Expedition.mapHeight - 40)).contains(p.y), "\(kind) y \(p.y)")
        }
        // Planets and their labels need room: no two closer than a planet and a label.
        for i in points.indices {
            for j in points.indices where j > i {
                let a = points[i].1, b = points[j].1
                let distance = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
                XCTAssertGreaterThan(distance, 110, "\(points[i].0) and \(points[j].0) overlap")
            }
        }
    }

    func testSitesAreSeededLevelsThatNeverChange() throws {
        let pack = try XCTUnwrap(Expedition.pack(for: .sudoku))
        XCTAssertEqual(pack.id, "expedition.sudoku")
        XCTAssertEqual(pack.levels.map(\.difficulty), Expedition.siteDifficulties)
        XCTAssertEqual(pack.stages.reduce(0) { $0 + $1.count }, pack.levels.count)
        XCTAssertEqual(Expedition.pack(id: "expedition.sudoku"), pack)
        XCTAssertNil(Expedition.pack(id: "lo-shu"), "packs from the catalog are not expedition planets")
        XCTAssertNil(PackCatalog.bundled.pack(id: pack.id), "expedition planets are not sold as packs")
        XCTAssertTrue(Expedition.isExpedition(pack.id))
        XCTAssertFalse(Expedition.isExpedition("lo-shu"))

        // Every site of every planet has its own seed, and rebuilding it gives the same puzzle.
        let seeds = Expedition.kinds.compactMap(Expedition.pack(for:)).flatMap(\.levels).map(\.seed)
        XCTAssertEqual(Set(seeds).count, seeds.count)
        let ref = PackLevelRef(packID: "expedition.latinSquare", index: 2)
        let first = try XCTUnwrap(Expedition.level(ref)).puzzle()
        let again = try XCTUnwrap(Expedition.level(ref)).puzzle()
        XCTAssertEqual(first, again)
        XCTAssertTrue(PuzzleValidator.validate(first).isValid)
    }

    func testTheRouteOpensASystemAtATime() {
        var solved: [String: Set<Int>] = [:]
        let lookup: (String) -> Set<Int> = { solved[$0] ?? [] }
        XCTAssertEqual(Expedition.openSystems(solved: lookup), 1)
        XCTAssertTrue(Expedition.isOpen(.sudoku, solved: lookup))
        XCTAssertFalse(Expedition.isOpen(.takuzu, solved: lookup), "the second system starts closed")
        XCTAssertEqual(Expedition.suggestedPlanet(solved: lookup), .sudoku)

        // Sites open in order on each planet.
        let sudoku = Expedition.packID(for: .sudoku)
        XCTAssertTrue(Expedition.isOpen(PackLevelRef(packID: sudoku, index: 0), solved: lookup))
        XCTAssertFalse(Expedition.isOpen(PackLevelRef(packID: sudoku, index: 1), solved: lookup))
        solved[sudoku] = [0]
        XCTAssertTrue(Expedition.isOpen(PackLevelRef(packID: sudoku, index: 1), solved: { solved[$0] ?? [] }))
        XCTAssertFalse(Expedition.isOpen(PackLevelRef(packID: sudoku, index: 5), solved: { solved[$0] ?? [] }))

        // Three sites anywhere in Lumen chart the jump to Vesper, and only Vesper.
        solved[Expedition.packID(for: .latinSquare)] = [0, 1]
        XCTAssertEqual(Expedition.openSystems(solved: { solved[$0] ?? [] }), 2)
        XCTAssertTrue(Expedition.isOpen(.takuzu, solved: { solved[$0] ?? [] }))
        XCTAssertFalse(Expedition.isOpen(.jigsawSudoku, solved: { solved[$0] ?? [] }))
        XCTAssertTrue(Expedition.isOpen(PackLevelRef(packID: Expedition.packID(for: .takuzu), index: 0),
                                        solved: { solved[$0] ?? [] }))

        // Solved sites in a later system don't skip one that isn't charted yet.
        solved[Expedition.packID(for: .maze)] = [0, 1, 2]
        XCTAssertEqual(Expedition.openSystems(solved: { solved[$0] ?? [] }), 2)
    }

    func testTheSuggestedPlanetIsTheFirstUnfinishedOne() {
        var solved: [String: Set<Int>] = [:]
        solved[Expedition.packID(for: .sudoku)] = Set(Expedition.siteDifficulties.indices)
        XCTAssertEqual(Expedition.suggestedPlanet(solved: { solved[$0] ?? [] }), .latinSquare)

        // With all of Lumen explored the route points to Vesper, unless the player can't enter it.
        let lumen = Expedition.systems[0]
        for kind in lumen.kinds { solved[Expedition.packID(for: kind)] = Set(Expedition.siteDifficulties.indices) }
        XCTAssertEqual(Expedition.suggestedPlanet(solved: { solved[$0] ?? [] }), .takuzu)
        XCTAssertEqual(Expedition.suggestedPlanet(solved: { solved[$0] ?? [] }, canEnter: { $0 == lumen }), lumen.kinds.last)
    }
}
