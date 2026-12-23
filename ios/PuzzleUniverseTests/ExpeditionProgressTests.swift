import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

@MainActor
final class ExpeditionProgressTests: XCTestCase {
    func testWeeklyCosmosPersistsAndKeepsHistoricalSessions() throws {
        let suite = "ExpeditionProgress-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monday = DayKey(year: 2026, month: 12, day: 21)
        let store = ProgressStore(defaults: defaults)
        store.setClock { monday.date().addingTimeInterval(12 * 3600) }
        let original = store.expeditionCosmos
        XCTAssertEqual(original.id, .curated)
        let originalRef = PackLevelRef(packID: original.packID(for: .sudoku), index: 0)
        let futureID = ExpeditionCosmos.ID.weekly(containing: monday)
        let futureRef = PackLevelRef(packID: futureID.packID(for: .sudoku), index: 0)
        XCTAssertFalse(store.isExpeditionSiteOpen(futureRef))
        XCTAssertFalse(store.advanceExpedition())

        func complete(_ cosmos: ExpeditionCosmos, in store: ProgressStore) {
            for kind in cosmos.kinds {
                for i in cosmos.siteDifficulties.indices {
                    store.markPackLevelSolved(.init(packID: cosmos.packID(for: kind), index: i))
                }
            }
        }
        complete(original, in: store)
        let oldPuzzle = try XCTUnwrap(Expedition.level(originalRef)).puzzle()
        store.save(GameSession(puzzle: oldPuzzle, packLevel: originalRef))
        XCTAssertTrue(store.advanceExpedition())
        XCTAssertFalse(store.advanceExpedition())
        XCTAssertTrue(store.isExpeditionSiteOpen(futureRef))
        XCTAssertTrue(store.isExpeditionSiteOpen(originalRef))
        XCTAssertEqual(store.expeditionSitesSolved, 0)
        XCTAssertEqual(store.expeditionSitesSolved(in: original), original.totalSites)
        let new = store.expeditionCosmos
        let newPuzzle = try XCTUnwrap(Expedition.level(futureRef)).puzzle()
        XCTAssertNotEqual(oldPuzzle.id, newPuzzle.id)
        store.save(GameSession(puzzle: newPuzzle, packLevel: futureRef))
        store.travel(to: .sudoku, in: new)
        store.flush()

        let reload = ProgressStore(defaults: defaults)
        reload.setClock { monday.offset(by: 21).date().addingTimeInterval(12 * 3600) }
        XCTAssertEqual(reload.expeditionCosmos.id, futureID)
        XCTAssertEqual(reload.savedSession(id: oldPuzzle.id)?.packLevel, originalRef)
        XCTAssertEqual(reload.savedSession(id: newPuzzle.id)?.packLevel, futureRef)
        XCTAssertEqual(reload.expeditionLocation(policy: .init(rules: .standard, entitlements: .none)), .sudoku)
        XCTAssertFalse(reload.advanceExpedition(), "an unfinished Cosmos survives missed weeks")
        complete(new, in: reload)
        XCTAssertTrue(reload.advanceExpedition())
        XCTAssertEqual(reload.expeditionCosmos.id, .weekly(containing: monday.offset(by: 21)))
        XCTAssertEqual(reload.expeditionCosmosIDs, [.curated, futureID, reload.expeditionCosmos.id])
        XCTAssertFalse(reload.isExpeditionSiteOpen(.init(packID: ExpeditionCosmos.ID.weekly(containing: monday.offset(by: 7)).packID(for: .sudoku), index: 0)))
    }
}
