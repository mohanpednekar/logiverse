import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalLeaguePublicationTests: XCTestCase {
    private let scope = CanonicalScope(cloudUser: "cloud", gamePlayer: "player", environment: .internalTest)
    private let week = LeagueWeek(containing: DayKey(year: 2027, month: 1, day: 4))

    private func setup() throws -> (CanonicalLeaguePublication, CanonicalLeagueScore) {
        let map = try XCTUnwrap(CanonicalLeagueBoardMap(boards: ["2:9": "test-protostar", "2:5": "test-magnetar"]))
        let score = CanonicalLeagueScore(week: week, league: .protostar, version: .expanded, seconds: 6200)
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        return (try XCTUnwrap(CanonicalLeaguePublication(score: score, scope: scope, calendar: calendar, map: map)), score)
    }

    func testExactOccurrenceAndPinnedTimezone() throws {
        let (plan, score) = try setup()
        let original = plan.occurrence
        XCTAssertTrue(plan.accepts(original, at: original.start))
        XCTAssertFalse(plan.accepts(original, at: original.end))
        XCTAssertFalse(plan.accepts(.init(boardID: "test-magnetar", start: original.start, end: original.end), at: original.start))
        XCTAssertFalse(plan.accepts(.init(boardID: original.boardID, start: original.end, end: original.end.addingTimeInterval(604800)), at: original.end))
        let map = try XCTUnwrap(CanonicalLeagueBoardMap(boards: ["2:9": "test-protostar"]))
        let india = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Asia/Kolkata"))
        let differentCalendar = try XCTUnwrap(CanonicalLeaguePublication(score: score, scope: scope, calendar: india, map: map))
        XCTAssertFalse(differentCalendar.accepts(original, at: original.start))
        XCTAssertNil(CanonicalLeagueBoardMap(boards: ["2:9": "same", "2:5": "same"]))
        XCTAssertNil(CanonicalLeagueBoardMap(boards: ["1:9": "invalid-classic"]))
        XCTAssertNil(CanonicalLeaguePublication(score: score, scope: .init(cloudUser: "cloud", gamePlayer: "player", environment: .production), calendar: india, map: map))
    }

    func testLostAckReadBackAndStaleWrongEntryRefusal() throws {
        let (plan, score) = try setup()
        let active = plan.occurrence.start.addingTimeInterval(60)
        func entry(player: String = "player", seconds: Int = 6200, context: Int? = nil,
                   date: Date? = nil, rank: Int = 3, participants: Int = 5) -> CanonicalLeagueProviderEntry {
            .init(player: player, seconds: seconds, context: context ?? plan.context,
                  date: date ?? active, rank: rank, participants: participants)
        }
        XCTAssertEqual(plan.decision(for: nil), .submit)
        XCTAssertEqual(plan.decision(for: entry()), .confirmed) // retry sees already committed
        XCTAssertEqual(plan.decision(for: entry(seconds: score.seconds + 1)), .submit)
        XCTAssertEqual(plan.decision(for: entry(seconds: score.seconds - 1)), .refuse)
        XCTAssertEqual(plan.decision(for: entry(player: "other")), .refuse)
        XCTAssertEqual(plan.decision(for: entry(context: plan.context + 1)), .refuse)
        XCTAssertEqual(plan.decision(for: entry(date: plan.occurrence.end)), .refuse)
        XCTAssertEqual(plan.decision(for: entry(rank: 6)), .refuse)
        XCTAssertFalse(plan.verifiesClosedStanding(entry(), observed: plan.occurrence, at: active))
        XCTAssertTrue(plan.verifiesClosedStanding(entry(), observed: plan.occurrence, at: plan.occurrence.end))
        XCTAssertFalse(plan.verifiesClosedStanding(entry(seconds: score.seconds - 1), observed: plan.occurrence, at: plan.occurrence.end))
    }

    func testLegacyPartialWeekStatementCannotPublish() throws {
        let (plan, score) = try setup()
        let encoder = JSONEncoder()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(score)) as? [String: Any])
        json.removeValue(forKey: "basis")
        let legacy = try JSONDecoder().decode(CanonicalLeagueScore.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.basis)
        XCTAssertNotEqual(score.identity, legacy.identity)
        let map = try XCTUnwrap(CanonicalLeagueBoardMap(boards: ["2:9": plan.occurrence.boardID]))
        let calendar = try XCTUnwrap(CanonicalCalendar(timeZoneID: "Etc/UTC"))
        XCTAssertNil(CanonicalLeaguePublication(score: legacy, scope: scope, calendar: calendar, map: map))
    }
}
