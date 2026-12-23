import XCTest
@testable import PuzzleCore

final class ExpeditionCosmosTests: XCTestCase {
    private let monday = DayKey(year: 2026, month: 12, day: 21)

    func testCuratedIdentityAndPacksAreUnchanged() throws {
        let cosmos = ExpeditionCosmos(id: .curated)
        XCTAssertEqual(cosmos.systems, Expedition.systems)
        XCTAssertEqual(cosmos.totalSites, Expedition.totalSites)
        for kind in Expedition.kinds {
            XCTAssertEqual(cosmos.pack(for: kind), Expedition.pack(for: kind))
            XCTAssertEqual(cosmos.position(of: kind), Expedition.position(of: kind))
            XCTAssertEqual(Expedition.pack(id: cosmos.packID(for: kind)), Expedition.pack(for: kind))
        }
    }

    func testWeeklyIdentityAndLayoutAreDeterministicAndPreserveEntitlements() throws {
        let id = ExpeditionCosmos.ID.weekly(containing: monday)
        XCTAssertEqual(id, .weeklyV1(monday: monday))
        XCTAssertEqual(id, .weekly(containing: monday.offset(by: 6)))
        let next = ExpeditionCosmos.ID.weekly(containing: monday.offset(by: 7))
        XCTAssertNotEqual(id, next)
        let a = ExpeditionCosmos(id: id)
        XCTAssertEqual(a, ExpeditionCosmos(id: id))
        let b = ExpeditionCosmos(id: next)
        XCTAssertNotEqual(a.systems, b.systems)
        for week in 0..<10 {
            let cosmos = ExpeditionCosmos(id: .weekly(containing: monday.offset(by: week * 7)))
            XCTAssertEqual(Set(cosmos.kinds), Set(Expedition.kinds))
            XCTAssertEqual(cosmos.kinds.count, Expedition.kinds.count)
            XCTAssertEqual(cosmos.totalSites, 115)
            XCTAssertEqual(Set(cosmos.systems[0].kinds), Set(Expedition.systems[0].kinds))
            XCTAssertEqual(cosmos.systems.map(\.id), Expedition.systems.map(\.id))
            let positions = cosmos.kinds.map(cosmos.position(of:))
            for i in positions.indices {
                let p = positions[i]
                XCTAssertTrue((40...(Expedition.mapWidth-40)).contains(p.x))
                XCTAssertTrue((40...(Expedition.mapHeight-40)).contains(p.y))
                for q in positions.dropFirst(i+1) {
                    XCTAssertGreaterThan(hypot(p.x - q.x, p.y - q.y), 110)
                }
            }
        }
    }

    func testGeneratedPackResolutionAndPuzzleSeedsAreHistoric() throws {
        let cosmos = ExpeditionCosmos(id: .weekly(containing: monday))
        let next = ExpeditionCosmos(id: .weekly(containing: monday.offset(by: 7)))
        let pack = try XCTUnwrap(cosmos.pack(for: .sudoku))
        XCTAssertEqual(Expedition.pack(id: pack.id), pack)
        XCTAssertEqual(Expedition.kind(ofPack: pack.id), .sudoku)
        XCTAssertNotEqual(pack.id, next.packID(for: .sudoku))
        XCTAssertNotEqual(pack.id, Expedition.packID(for: .sudoku))
        let all = cosmos.kinds.compactMap(cosmos.pack(for:)).flatMap(\.levels)
        XCTAssertEqual(Set(all.map(\.seed)).count, all.count)
        for level in all {
            XCTAssertEqual(Expedition.level(level.ref), level)
            let puzzle = level.puzzle()
            XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid, "\(level.id)")
        }
        let first = try XCTUnwrap(pack.level(0))
        XCTAssertEqual(Expedition.level(first.ref)?.puzzle(), first.puzzle())
        XCTAssertNotEqual(first.seed, next.pack(for: .sudoku)?.level(0)?.seed)
        XCTAssertNil(ExpeditionCosmos.ID.parse(packID: "expedition.w2.1.sudoku"))
        XCTAssertNil(ExpeditionCosmos.ID.parse(packID: "expedition.w1.\(monday.dayNumber + 1).sudoku"))
        XCTAssertNil(ExpeditionCosmos.ID.parse(packID: "expedition.w1.999999999999999999.sudoku"))
    }

    func testIncompleteCosmosSurvivesWeeksAndAdvanceIsOncePerWeek() throws {
        var history = ExpeditionCosmosHistory()
        var solved: [String: Set<Int>] = [:]
        func complete(_ id: ExpeditionCosmos.ID) {
            let cosmos = ExpeditionCosmos(id: id)
            for kind in cosmos.kinds { solved[cosmos.packID(for: kind)] = Set(cosmos.siteDifficulties.indices) }
        }
        XCTAssertNil(history.advanceIfEligible(today: monday) { solved[$0] ?? [] })
        let curated = ExpeditionCosmos(id: .curated)
        // Invalid indexes must not count as solved.
        for kind in curated.kinds { solved[curated.packID(for: kind)] = [99,100,101,102,103] }
        XCTAssertNil(history.advanceIfEligible(today: monday) { solved[$0] ?? [] })
        complete(.curated)
        let first = try XCTUnwrap(history.advanceIfEligible(today: monday) { solved[$0] ?? [] })
        XCTAssertEqual(first, .weekly(containing: monday))
        XCTAssertEqual(history.completed, [.curated])
        XCTAssertNil(history.advanceIfEligible(today: monday.offset(by: 21)) { solved[$0] ?? [] })
        XCTAssertEqual(history.current, first)
        complete(first)
        XCTAssertNil(history.advanceIfEligible(today: monday.offset(by: 6)) { solved[$0] ?? [] })
        XCTAssertNil(history.advanceIfEligible(today: monday.offset(by: -7)) { solved[$0] ?? [] })
        let later = try XCTUnwrap(history.advanceIfEligible(today: monday.offset(by: 21)) { solved[$0] ?? [] })
        XCTAssertEqual(later, .weekly(containing: monday.offset(by: 21)))
        XCTAssertEqual(history.completed, [.curated, first])
        XCTAssertEqual(try JSONDecoder().decode(ExpeditionCosmosHistory.self, from: JSONEncoder().encode(history)), history)
    }

    func testRouteUsesLocalCosmosProgressAndGeneratedSystemEntitlements() throws {
        let cosmos = ExpeditionCosmos(id: .weekly(containing: monday))
        let original = ExpeditionCosmos(id: .curated)
        let first = try XCTUnwrap(cosmos.systems.first?.kinds.first)
        let second = try XCTUnwrap(cosmos.systems[1].kinds.first)
        var solved = [original.packID(for: first): Set(original.siteDifficulties.indices)]
        let free = PackLevelRef(packID: cosmos.packID(for: first), index: 0)
        let paid = PackLevelRef(packID: cosmos.packID(for: second), index: 0)
        XCTAssertTrue(Expedition.isOpen(free) { solved[$0] ?? [] })
        XCTAssertFalse(Expedition.isOpen(paid) { solved[$0] ?? [] })
        solved[free.packID] = [0, 1, 2]
        XCTAssertTrue(Expedition.isOpen(paid) { solved[$0] ?? [] })
        XCTAssertFalse(cosmos.isOpen(PackLevelRef(packID: original.packID(for: first), index: 0)) { solved[$0] ?? [] })
    }
}
