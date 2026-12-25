import XCTest
@testable import PuzzleCore

final class JourneyHonorTests: XCTestCase {
    func testHonorsAreDeterministicAndOnlyActualLeavesCount() throws {
        let history = ExpeditionCosmosHistory()
        let packID = Expedition.packID(for: .sudoku)
        var solved = [packID: Set([0, 2, 999])]
        let partial = JourneyHonors.earned(history: history) { solved[$0] ?? [] }
        XCTAssertEqual(partial.count, 1)
        XCTAssertEqual(partial.first?.kind, .relicFragment)
        XCTAssertEqual(partial, JourneyHonors.earned(history: history) { solved[$0] ?? [] })
        solved[packID] = Set(Expedition.siteDifficulties.indices)
        let complete = JourneyHonors.earned(history: history) { solved[$0] ?? [] }
        XCTAssertEqual(complete.filter { $0.kind == .relicFragment }.count, Expedition.siteDifficulties.count)
        XCTAssertEqual(complete.filter { $0.kind == .relic }.count, 1)
        XCTAssertEqual(complete.filter { $0.kind == .boardSkin }.count, 1)
        XCTAssertTrue(partial.isSubset(of: complete))
        XCTAssertEqual(Set(complete.map(\.id)).count, complete.count)
        XCTAssertEqual(try JSONDecoder().decode(Set<JourneyHonor>.self, from: JSONEncoder().encode(complete)), complete)
    }

    func testUnactivatedGeneratedMapCannotAwardHonor() {
        let id = ExpeditionCosmos.ID.journeyV3(started: 1_800_000_000, galaxy: 0)
        let map = ExpeditionCosmos(id: id)
        var solved: [String: Set<Int>] = [:]
        for kind in map.kinds { solved[map.packID(for: kind)] = Set(map.siteDifficulties(for: kind).indices) }
        XCTAssertTrue(JourneyHonors.earned(history: .init()) { solved[$0] ?? [] }.isEmpty)
    }
}
