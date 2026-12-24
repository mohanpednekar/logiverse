import Foundation
import XCTest
@testable import PuzzleCore

final class CanonicalLeagueSettlementTests: XCTestCase {
    private let monday = DayKey(year: 2027, month: 1, day: 4)

    private func play(_ state: inout LeagueState, day: DayKey) throws -> CanonicalLeagueScore {
        state.join(today: day)
        let attempt = try XCTUnwrap(state.startAttempt(today: day))
        state.markOpened(attempt, at: 1000)
        XCTAssertTrue(state.recordSolve(attempt, at: 1030, played: 30, aided: false, today: day))
        let week = try XCTUnwrap(state.week)
        return CanonicalLeagueScore(week: week, league: state.league, version: state.rulesVersion,
                                    seconds: Int(state.weekSeconds(week, from: 0).rounded()))
    }

    func testRelativeSeatsWithoutFabricatedPopulationAndOverflow() {
        let single = LeagueRules.bands(in: .asteroid, version: .expanded, population: 1)
        XCTAssertEqual([single.up, single.stay, single.down], [0,1,0])
        let small = LeagueRules.bands(in: .comet, version: .expanded, population: 17)
        XCTAssertEqual([small.up, small.stay, small.down], [13,3,1])
        XCTAssertEqual(LeagueRules.league(after: 13, in: .comet, version: .expanded, population: 17), .moon)
        XCTAssertEqual(LeagueRules.league(after: 14, in: .comet, version: .expanded, population: 17), .comet)
        XCTAssertEqual(LeagueRules.league(after: 17, in: .comet, version: .expanded, population: 17), .asteroid)
        XCTAssertNil(LeagueRules.league(after: 18, in: .comet, version: .expanded, population: 17))
        let huge = LeagueRules.bands(in: .comet, version: .expanded, population: Int.max)
        XCTAssertEqual(huge.up + huge.down + huge.stay, Int.max)
    }

    func testFirstPromotionOnceAndRePromotionNormalReward() throws {
        var league = LeagueState()
        let first = try play(&league, day: monday)
        let secondDay = monday.offset(by: 7)
        let promoted = try league.settleVerified(score: first, rank: 1, population: 17, today: secondDay)
        XCTAssertEqual(promoted.first?.next, .comet)
        XCTAssertEqual(promoted.first?.photonReward, 40)
        XCTAssertEqual(promoted.first?.rankedPopulation, 17)
        XCTAssertEqual(league.leagueBonus, 20)
        XCTAssertThrowsError(try league.settleVerified(score: first, rank: 1, population: 17, today: secondDay))
        let second = try play(&league, day: secondDay)
        let thirdDay = secondDay.offset(by: 7)
        let demoted = try league.settleVerified(score: second, rank: 17, population: 17, today: thirdDay)
        XCTAssertEqual(demoted.first?.next, .asteroid)
        XCTAssertEqual(demoted.first?.photonReward, 10)
        let third = try play(&league, day: thirdDay)
        let regained = try league.settleVerified(score: third, rank: 1, population: 17, today: thirdDay.offset(by: 7))
        XCTAssertEqual(regained.first?.next, .comet)
        XCTAssertEqual(regained.first?.photonReward, 20)
    }

    func testExpiredPlayedWeekHasNoContestRankRewardOrMovementAndOnlyLaterInactivityApplies() throws {
        var league = LeagueState()
        let first = try play(&league, day: monday)
        let secondDay = monday.offset(by: 7)
        _ = try league.settleVerified(score: first, rank: 1, population: 17, today: secondDay)
        XCTAssertEqual(league.league, .comet)
        let held = try play(&league, day: secondDay)
        // Never resolve early from time alone.
        XCTAssertThrowsError(try league.settleExpiredNoContest(score: held, today: secondDay.offset(by: 28)))
        let returnDay = held.week.next.monday.offset(by: 31)
        let inactive = try league.settleExpiredNoContest(score: held, today: returnDay)
        XCTAssertNil(league.results.first(where: { $0.week == held.week }))
        XCTAssertEqual(inactive.first?.week, held.week.next)
        XCTAssertEqual(inactive.first?.league, .comet) // no change during the played, unverified week
        XCTAssertEqual(inactive.map(\.next), [.asteroid, .asteroid])
        XCTAssertEqual(inactive.map(\.photonReward), [0, 0])
        XCTAssertTrue(inactive.allSatisfy { $0.rankedPopulation == nil })
        XCTAssertFalse(league.hasJoined)
        XCTAssertEqual(league.week, LeagueWeek(containing: returnDay))
        XCTAssertThrowsError(try league.settleExpiredNoContest(score: held, today: returnDay))
        XCTAssertThrowsError(try league.settleVerified(score: held, rank: 1, population: 17, today: returnDay))
        // Rejoin today, and a previously earned promotion cannot double again.
        let new = try play(&league, day: returnDay)
        let promoted = try league.settleVerified(score: new, rank: 1, population: 17,
                                                today: new.week.next.monday)
        XCTAssertEqual(promoted.first?.next, .comet)
        XCTAssertEqual(promoted.first?.photonReward, 20)
    }

    func testMissedWeeksAfterVerifiedPromotionStillDemoteAndDropMembership() throws {
        var league = LeagueState()
        let first = try play(&league, day: monday)
        let results = try league.settleVerified(score: first, rank: 1, population: 17, today: monday.offset(by: 21))
        XCTAssertEqual(results.map(\.next), [.comet, .asteroid, .asteroid])
        XCTAssertEqual(results.map(\.photonReward), [40, 0, 0])
        XCTAssertEqual(results.map(\.rankedPopulation), [17, nil, nil])
        XCTAssertTrue(results.last?.leftLeague == true)
        XCTAssertFalse(league.hasJoined)
        XCTAssertEqual(league.leagueBonus, 0)
    }
}
