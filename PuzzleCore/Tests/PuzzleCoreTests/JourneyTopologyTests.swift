import XCTest
@testable import PuzzleCore

final class JourneyTopologyTests: XCTestCase {
    func testDeterministicNestedTopologyAndUniquePackIDs() throws {
        for offset in 0..<12 {
            let started = 1_800_000_000 + Int64(offset)
            let topology = JourneyTopology(started: started)
            XCTAssertEqual(topology, JourneyTopology(started: started))
            XCTAssertEqual(topology.clusters.count, 2)
            XCTAssertTrue((4...6).contains(topology.galaxies.count))
            var packIDs = Set<String>()
            var work = 0
            for cluster in topology.clusters {
                XCTAssertTrue((2...3).contains(cluster.galaxies.count))
                for galaxy in cluster.galaxies {
                    XCTAssertEqual(galaxy.clusterIndex, cluster.index)
                    let id = try XCTUnwrap(topology.mapID(galaxy.index))
                    let map = ExpeditionCosmos(id: id)
                    XCTAssertEqual(map, ExpeditionCosmos(id: id))
                    XCTAssertTrue((14_400...21_600).contains(map.estimatedWorkSeconds))
                    work += map.estimatedWorkSeconds
                    XCTAssertEqual(Set(map.kinds.flatMap { map.siteDifficulties(for: $0) }), Set(Difficulty.allCases))
                    for kind in map.kinds {
                        let pack = try XCTUnwrap(map.pack(for: kind))
                        XCTAssertTrue(packIDs.insert(pack.id).inserted)
                        XCTAssertEqual(Expedition.pack(id: pack.id), pack)
                        XCTAssertEqual(ExpeditionCosmos.ID.parse(packID: pack.id)?.id, id)
                    }
                }
            }
            XCTAssertTrue((57_600...129_600).contains(work))
            XCTAssertNil(topology.mapID(-1))
            XCTAssertNil(topology.mapID(topology.galaxies.count))
            XCTAssertFalse(ExpeditionCosmos(id: .journeyV3(started: started, galaxy: 99)).isComplete { _ in [] })
            XCTAssertNil(Expedition.pack(id: "expedition.v3.\(started).99.sudoku"))
        }
    }

    func testJourneyAdvanceRequiresEverySiteAndPreservesOldMaps() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var history = ExpeditionCosmosHistory()
        var solved: [String: Set<Int>] = [:]
        func complete(_ id: ExpeditionCosmos.ID) {
            let map = ExpeditionCosmos(id: id)
            for kind in map.kinds { solved[map.packID(for: kind)] = Set(map.siteDifficulties(for: kind).indices) }
        }
        XCTAssertEqual(history.chapter { solved[$0] ?? [] }, .inception)
        XCTAssertNil(history.advanceJourneyIfEligible(now: start) { solved[$0] ?? [] })
        solved[Expedition.packID(for: .sudoku)] = Set(Expedition.siteDifficulties.indices)
        XCTAssertEqual(history.chapter { solved[$0] ?? [] }, .probe)
        complete(.curated)
        XCTAssertEqual(history.chapter { solved[$0] ?? [] }, .expedition)
        let root = JourneyTopology(started: Int64(start.timeIntervalSince1970))
        for galaxy in root.galaxies {
            let id = try XCTUnwrap(history.advanceJourneyIfEligible(now: start) { solved[$0] ?? [] })
            XCTAssertEqual(id, root.mapID(galaxy.index))
            XCTAssertNil(history.advanceJourneyIfEligible(now: start) { solved[$0] ?? [] })
            complete(id)
            if galaxy.index == 1 {
                let first = ExpeditionCosmos(id: root.mapID(0)!)
                let pack = first.packID(for: .sudoku)
                let before = solved[pack]
                solved[pack] = []
                XCTAssertNil(history.advanceJourneyIfEligible(now: start) { solved[$0] ?? [] },
                             "a damaged prior sibling cannot be skipped")
                solved[pack] = before
            }
        }
        XCTAssertEqual(history.chapter { solved[$0] ?? [] }, .voyage)
        XCTAssertTrue(root.isComplete { solved[$0] ?? [] })
        let end = start.addingTimeInterval(ExpeditionCosmos.cooldown)
        XCTAssertNil(history.advanceJourneyIfEligible(now: end.addingTimeInterval(-1)) { solved[$0] ?? [] })
        let originalPack = ExpeditionCosmos(id: root.mapID(0)!).packID(for: .sudoku)
        let original = solved[originalPack]
        solved[originalPack] = []
        XCTAssertNil(history.advanceJourneyIfEligible(now: end) { solved[$0] ?? [] })
        solved[originalPack] = original
        let next = try XCTUnwrap(history.advanceJourneyIfEligible(now: end) { solved[$0] ?? [] })
        XCTAssertNotEqual(next, root.mapID(0))
        XCTAssertEqual(history.activated.count, root.galaxies.count + 1)
        XCTAssertEqual(try JSONDecoder().decode(ExpeditionCosmosHistory.self, from: JSONEncoder().encode(history)), history)
    }
}
