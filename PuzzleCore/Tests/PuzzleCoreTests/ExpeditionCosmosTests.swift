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
    func testVoyageBoundedWorkVariableTopologyAndDifficulty() throws {
        var shapes = Set<String>()
        for offset in 0..<32 {
            let id = ExpeditionCosmos.ID.voyageV2(started: 1_800_000_000 + Int64(offset))
            let cosmos = ExpeditionCosmos(id: id)
            XCTAssertEqual(cosmos, ExpeditionCosmos(id: id))
            XCTAssertTrue((14_400...21_600).contains(cosmos.estimatedWorkSeconds))
            XCTAssertEqual(Set(cosmos.kinds.flatMap { cosmos.siteDifficulties(for: $0) }), Set(Difficulty.allCases))
            XCTAssertEqual(Set(cosmos.systems[0].kinds), Set(Expedition.systems[0].kinds))
            XCTAssertEqual(Set(cosmos.kinds).count, cosmos.kinds.count)
            shapes.insert(cosmos.systems.map { "\($0.kinds.count):\($0.starCount)" }.joined(separator: ","))
            for kind in cosmos.kinds {
                let sites = cosmos.siteDifficulties(for: kind)
                XCTAssertEqual(sites, sites.sorted())
                XCTAssertEqual(Expedition.pack(id: cosmos.packID(for: kind)), cosmos.pack(for: kind))
                XCTAssertEqual(cosmos.pack(for: kind)?.levels.count, sites.count)
            }
        }
        XCTAssertGreaterThan(shapes.count, 3)
    }

    func testVoyageFullCompletionAndStartAnchoredCooldown() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var history = ExpeditionCosmosHistory()
        var solved: [String: Set<Int>] = [:]
        func complete(_ cosmos: ExpeditionCosmos) {
            for kind in cosmos.kinds {
                solved[cosmos.packID(for: kind)] = Set(cosmos.siteDifficulties(for: kind).indices)
            }
        }
        complete(.init(id: .curated))
        let id = try XCTUnwrap(history.advanceVoyageIfEligible(now: start) { solved[$0] ?? [] })
        let cosmos = ExpeditionCosmos(id: id)
        XCTAssertEqual(id.startedAt, start)
        let next = start.addingTimeInterval(ExpeditionCosmos.cooldown)
        XCTAssertEqual(history.nextVoyageAt, next)
        XCTAssertNil(history.advanceVoyageIfEligible(now: next) { solved[$0] ?? [] })
        complete(cosmos)
        let last = try XCTUnwrap(cosmos.kinds.last)
        solved[cosmos.packID(for: last)]?.remove(cosmos.siteDifficulties(for: last).count - 1)
        XCTAssertNil(history.advanceVoyageIfEligible(now: next) { solved[$0] ?? [] })
        complete(cosmos)
        XCTAssertNil(history.advanceVoyageIfEligible(now: next.addingTimeInterval(-1)) { solved[$0] ?? [] })
        XCTAssertNil(history.advanceVoyageIfEligible(now: start.addingTimeInterval(-1)) { solved[$0] ?? [] })
        XCTAssertNotNil(history.advanceVoyageIfEligible(now: next) { solved[$0] ?? [] })
        XCTAssertEqual(history.completed, [.curated, id])
        XCTAssertEqual(try JSONDecoder().decode(ExpeditionCosmosHistory.self, from: JSONEncoder().encode(history)), history)
    }

    func testVoyageRouteRequiresEverySiteInPrecedingSystem() throws {
        let cosmos = ExpeditionCosmos(id: .voyageV2(started: 1_800_000_000))
        var progress: [String: Set<Int>] = [:]
        let first = cosmos.systems[0]
        for kind in first.kinds { progress[cosmos.packID(for: kind)] = Set(cosmos.siteDifficulties(for: kind).indices) }
        let last = try XCTUnwrap(first.kinds.last)
        progress[cosmos.packID(for: last)]?.remove(0)
        XCTAssertEqual(cosmos.openSystems { progress[$0] ?? [] }, 1)
        progress[cosmos.packID(for: last)]?.insert(0)
        XCTAssertEqual(cosmos.openSystems { progress[$0] ?? [] }, 2)
    }

}
