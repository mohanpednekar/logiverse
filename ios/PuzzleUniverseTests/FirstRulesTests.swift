import Foundation
import PuzzleCore
import XCTest
@testable import PuzzleUniverse

/// The first time a player meets a puzzle type, its rules open by themselves, once.
final class FirstRulesTests: XCTestCase {
    @MainActor
    private func makeStore(_ suite: String) throws -> ProgressStore {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return ProgressStore(defaults: defaults)
    }

    @MainActor
    func testRulesOpenOnTheFirstMeetingOnly() async throws {
        let store = try makeStore("FirstRules-once")
        XCTAssertTrue(store.isFirstMeeting(.futoshiki))

        let first = GameModel(route: .new(.futoshiki, .easy), store: store)
        await first.load()
        first.stop()
        XCTAssertTrue(first.rulesDue, "a type the player has never met shows its rules")
        XCTAssertFalse(store.isFirstMeeting(.futoshiki))

        let second = GameModel(route: .new(.futoshiki, .easy), store: store)
        await second.load()
        second.stop()
        XCTAssertFalse(second.rulesDue, "the rules open by themselves only once")
        XCTAssertTrue(store.isFirstMeeting(.sudoku), "each type has its own first meeting")
    }

    @MainActor
    func testTypesPlayedBeforeCountAsMet() throws {
        let store = try makeStore("FirstRules-played")
        store.recordStart(.sudoku)
        XCTAssertFalse(store.isFirstMeeting(.sudoku), "players who already know a type aren't shown its rules again")
    }
}
