import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

@MainActor
final class ExpeditionProgressTests: XCTestCase {
    func testVoyagePersistsAndKeepsHistoricalSessions() throws {
        let suite = "ExpeditionProgress-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monday = DayKey(year: 2026, month: 12, day: 21)
        let store = ProgressStore(defaults: defaults)
        store.setClock { monday.date().addingTimeInterval(12 * 3600) }
        let original = store.expeditionCosmos
        XCTAssertEqual(original.id, .curated)
        let originalRef = PackLevelRef(packID: original.packID(for: .sudoku), index: 0)
        let futureID = ExpeditionCosmos.ID.journeyV3(started: Int64(store.now().timeIntervalSince1970), galaxy: 0)
        let futureRef = PackLevelRef(packID: futureID.packID(for: .sudoku), index: 0)
        XCTAssertFalse(store.isExpeditionSiteOpen(futureRef))
        XCTAssertFalse(store.advanceExpedition())

        func complete(_ cosmos: ExpeditionCosmos, in store: ProgressStore) {
            for kind in cosmos.kinds {
                for i in cosmos.siteDifficulties(for: kind).indices {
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
        XCTAssertEqual(reload.expeditionCosmos.id, .journeyV3(started: Int64(store.now().timeIntervalSince1970), galaxy: 1))
        XCTAssertEqual(reload.expeditionCosmosIDs, [.curated, futureID, reload.expeditionCosmos.id])
        XCTAssertFalse(reload.isExpeditionSiteOpen(.init(packID: ExpeditionCosmos.ID.weekly(containing: monday.offset(by: 7)).packID(for: .sudoku), index: 0)))
    }
    func testLastRealVoyageSolveCreditsVaultOnceAcrossReload() throws {
        let suite = "VoyageReward-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let store = ProgressStore(defaults: defaults)
        store.setClock { start }
        for kind in store.expeditionCosmos.kinds {
            for i in store.expeditionCosmos.siteDifficulties(for: kind).indices {
                store.markPackLevelSolved(.init(packID: store.expeditionCosmos.packID(for: kind), index: i))
            }
        }
        var historic = store.saveSnapshot
        var history = store.expeditionHistory
        let oldID = try XCTUnwrap(history.advanceVoyageIfEligible(now: start, solved: { historic.packsSolved?[$0] ?? [] }))
        historic.expeditionCosmosHistory = history
        historic.latestVoyageStart = oldID.startedAt
        store.replaceSave(with: historic)
        let voyage = store.expeditionCosmos
        let final = PackLevelRef(packID: voyage.packID(for: .sudoku), index: voyage.siteDifficulties(for: .sudoku).count - 1)
        for kind in voyage.kinds {
            for i in voyage.siteDifficulties(for: kind).indices {
                let ref = PackLevelRef(packID: voyage.packID(for: kind), index: i)
                if ref != final { store.markPackLevelSolved(ref) }
            }
        }
        XCTAssertFalse(store.hasVoyageReward(voyage.id))
        let puzzle = try XCTUnwrap(Expedition.level(final)).puzzle()
        var session = GameSession(puzzle: puzzle, packLevel: final)
        for i in 0..<puzzle.cellCount where puzzle.givens[i] == nil { session.set(i, to: puzzle.solution[i]) }
        XCTAssertTrue(session.completed)
        let previous = store.tokensNow
        store.recordSolve(session)
        store.flush()
        XCTAssertTrue(store.hasVoyageReward(voyage.id))
        XCTAssertEqual(store.tokensNow.reserve, previous.reserve + 50)
        XCTAssertEqual(store.tokensNow.stored, previous.stored)
        XCTAssertEqual(store.tokensNow.purchased, previous.purchased)
        let restored = ProgressStore(defaults: defaults)
        restored.setClock { start }
        restored.recordSolve(session)
        XCTAssertEqual(restored.tokensNow.reserve, previous.reserve + 50)
        XCTAssertFalse(restored.advanceExpedition())
        restored.setClock { start.addingTimeInterval(ExpeditionCosmos.cooldown) }
        XCTAssertTrue(restored.advanceExpedition())
        restored.recordSolve(session)
        XCTAssertEqual(restored.tokensNow.reserve, previous.reserve + 50)
        restored.resetAll()
        XCTAssertTrue(restored.hasVoyageReward(voyage.id), "a progress reset preserves earned Vault reward identities")
        XCTAssertEqual(restored.tokensNow.reserve, previous.reserve + 50)
        for kind in restored.expeditionCosmos.kinds {
            for i in restored.expeditionCosmos.siteDifficulties(for: kind).indices {
                restored.markPackLevelSolved(.init(packID: restored.expeditionCosmos.packID(for: kind), index: i))
            }
        }
        XCTAssertFalse(restored.advanceExpedition(), "reset must not bypass the start-anchored cooldown")
        XCTAssertEqual(restored.expeditionNextVoyageAt, start.addingTimeInterval(2 * ExpeditionCosmos.cooldown))
    }

    func testNewJourneyCollectiblesPersistWithoutPhotonCredit() throws {
        let suite = "JourneyHonors-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProgressStore(defaults: defaults)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        store.setClock { start }
        let old = store.expeditionCosmos
        for kind in old.kinds {
            for index in old.siteDifficulties(for: kind).indices {
                store.markPackLevelSolved(.init(packID: old.packID(for: kind), index: index))
            }
        }
        XCTAssertTrue(store.advanceExpedition())
        let map = store.expeditionCosmos
        let last = PackLevelRef(packID: map.packID(for: .sudoku), index: map.siteDifficulties(for: .sudoku).count - 1)
        for kind in map.kinds {
            for index in map.siteDifficulties(for: kind).indices {
                let ref = PackLevelRef(packID: map.packID(for: kind), index: index)
                if ref != last { store.markPackLevelSolved(ref) }
            }
        }
        let puzzle = try XCTUnwrap(Expedition.level(last)).puzzle()
        var session = GameSession(puzzle: puzzle, packLevel: last)
        for index in 0..<puzzle.cellCount where puzzle.givens[index] == nil { session.set(index, to: puzzle.solution[index]) }
        XCTAssertTrue(session.completed)
        let reserve = store.tokensNow.reserve
        store.recordSolve(session)
        store.flush()
        let honors = Set(store.journeyHonors.map(\.id))
        XCTAssertTrue(store.journeyHonors.contains { $0.kind == .galaxyTheme && $0.id.contains(map.packID(for: .sudoku)) })
        XCTAssertFalse(store.hasVoyageReward(map.id))
        XCTAssertEqual(store.tokensNow.reserve, reserve)
        let restored = ProgressStore(defaults: defaults)
        restored.setClock { start }
        restored.recordSolve(session)
        XCTAssertEqual(Set(restored.journeyHonors.map(\.id)), honors)
        XCTAssertEqual(restored.tokensNow.reserve, reserve)
        XCTAssertTrue(restored.advanceExpedition(), "a sibling galaxy needs no new timer")
        restored.resetAll()
        XCTAssertTrue(honors.isSubset(of: Set(restored.journeyHonors.map(\.id))))
    }

}
