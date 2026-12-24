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
        XCTAssertNil(CanonicalLeaguePublication(score: score, scope: scope, calendar: india, map: map))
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

    func testClosedProofRequiresUniqueNeighborsExactScopeAndFreshRetention() throws {
        let (plan, score) = try setup()
        let active = plan.occurrence.start.addingTimeInterval(60)
        let closed = plan.occurrence.end.addingTimeInterval(10)
        let entry = CanonicalLeagueProviderEntry(player: scope.gamePlayer, seconds: score.seconds,
            context: plan.context, date: active, rank: 3, participants: 5)
        let faster = CanonicalLeagueNeighbor(rank: 2, seconds: score.seconds - 1, context: plan.context, date: active)
        let slower = CanonicalLeagueNeighbor(rank: 4, seconds: score.seconds + 1, context: plan.context, date: active)
        let map = try XCTUnwrap(CanonicalLeagueBoardMap(boards: ["2:9": plan.occurrence.boardID]))
        let evidence = try plan.closedEvidence(entry, observed: plan.occurrence, neighbors: [faster, slower], at: closed)
        XCTAssertNoThrow(try evidence.validate(scope: scope, score: score, map: map, trustedDate: closed))
        XCTAssertThrowsError(try evidence.validate(scope: .init(cloudUser: "other", gamePlayer: "player", environment: .internalTest),
                                                    score: score, map: map, trustedDate: closed))
        XCTAssertThrowsError(try evidence.validate(scope: scope, score: score, map: nil, trustedDate: closed))
        XCTAssertThrowsError(try evidence.validate(scope: scope, score: score, map: map, trustedDate: closed.addingTimeInterval(31)))
        XCTAssertThrowsError(try plan.closedEvidence(entry, observed: plan.occurrence, neighbors: [faster], at: closed))
        let tied = CanonicalLeagueNeighbor(rank: 4, seconds: score.seconds, context: plan.context, date: active)
        XCTAssertThrowsError(try plan.closedEvidence(entry, observed: plan.occurrence, neighbors: [faster, tied], at: closed))
        XCTAssertThrowsError(try plan.closedEvidence(entry, observed: plan.occurrence, neighbors: [faster, slower], at: active))
        XCTAssertThrowsError(try plan.closedEvidence(entry, observed: plan.occurrence, neighbors: [faster, slower],
                                                       at: plan.occurrence.end.addingTimeInterval(30 * 86400)))
        let single = CanonicalLeagueProviderEntry(player: scope.gamePlayer, seconds: score.seconds,
            context: plan.context, date: active, rank: 1, participants: 1)
        XCTAssertNoThrow(try plan.closedEvidence(single, observed: plan.occurrence, neighbors: [], at: closed))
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
