import XCTest
@testable import PuzzleCore

final class JourneyAnomalyTests: XCTestCase {
    func testOptionalAnomalyIsStableUniqueAndRequiresGenuineCompletion() throws {
        let ids: [ExpeditionCosmos.ID] = [
            .curated, .weekly(containing: DayKey(year: 2026, month: 12, day: 21)),
            .voyageV2(started: 1_800_000_000), .journeyV3(started: 1_800_000_000, galaxy: 0),
            .journeyV3(started: 1_800_000_000, galaxy: 1)
        ]
        var generated = Set<String>()
        for id in ids {
            let map = ExpeditionCosmos(id: id)
            let anomaly = try XCTUnwrap(JourneyAnomaly.pack(for: id))
            let level = try XCTUnwrap(anomaly.level(0))
            XCTAssertEqual(level.difficulty, .expert)
            XCTAssertTrue(generated.insert(anomaly.id).inserted)
            XCTAssertEqual(JourneyAnomaly.mapID(of: anomaly.id), id)
            XCTAssertEqual(Expedition.level(level.ref), level)
            XCTAssertEqual(Expedition.kind(ofPack: anomaly.id), level.kind)
            XCTAssertTrue(PuzzleValidator.validate(level.puzzle()).isValid)
            XCTAssertFalse(Expedition.isOpen(level.ref) { _ in [] })
            let solved = Dictionary(uniqueKeysWithValues: map.kinds.map {
                (map.packID(for: $0), Set(map.siteDifficulties(for: $0).indices))
            })
            XCTAssertTrue(Expedition.isOpen(level.ref) { solved[$0] ?? [] })
            XCTAssertTrue(map.isComplete { solved[$0] ?? [] }, "anomaly is not a required site")
            XCTAssertFalse(Expedition.isOpen(.init(packID: anomaly.id, index: 1)) { solved[$0] ?? [] })
            XCTAssertEqual(JourneyAnomaly.pack(for: id), anomaly)
            XCTAssertFalse(AccessPolicy(entitlements: .none).access(toSite: level, started: false) == .locked(.unavailable), "normal system entitlement still applies")
        }
        XCTAssertNil(JourneyAnomaly.pack(id: "expedition.anomaly.v3.1800000000.99.sudoku"))
    }
}
