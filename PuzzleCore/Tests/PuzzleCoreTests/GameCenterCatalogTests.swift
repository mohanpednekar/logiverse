import XCTest
@testable import PuzzleCore

final class GameCenterCatalogTests: XCTestCase {
    private let catalog = GameCenterCatalog.bundled

    func testEveryAchievementIsInTheCatalogWithTheGameWording() {
        XCTAssertEqual(catalog.achievements.map(\.id), Achievements.all.map(\.gameCenterID))
        XCTAssertEqual(catalog.achievements.map(\.title), Achievements.all.map(\.title))
        XCTAssertEqual(catalog.achievements.map(\.description), Achievements.all.map(\.detail))
        XCTAssertLessThanOrEqual(catalog.achievements.reduce(0) { $0 + $1.points }, 1000)
        XCTAssertTrue(catalog.achievements.allSatisfy { (1...100).contains($0.points) })
    }

    func testEveryBoardTheGameSubmitsToIsInTheCatalog() {
        let ids = Set(catalog.leaderboards.map(\.id))
        XCTAssertEqual(ids.count, catalog.leaderboards.count)
        for tier in Difficulty.allCases {
            if let id = GameCenterCatalog.dailyLeaderboardID(tier) { XCTAssertTrue(ids.contains(id), id) }
        }
        for league in League.allCases {
            XCTAssertTrue(ids.contains(GameCenterCatalog.leagueLeaderboardID(league)), "\(league)")
        }
        XCTAssertTrue(ids.contains(GameCenterCatalog.bestStreakLeaderboardID))
        XCTAssertTrue(catalog.challenges.allSatisfy { ids.contains($0.leaderboard) })
        XCTAssertEqual(Set(catalog.activities.map(\.id)), [GameCenterCatalog.todayActivityID,
                       GameCenterCatalog.leagueActivityID])
    }

    func testCatalogWordingFollowsTheApp() {
        let text = catalog.leaderboards.map { $0.name + $0.description }
            + catalog.activities.map { $0.name + $0.description }
            + catalog.challenges.map { $0.name + $0.description }
        XCTAssertFalse(text.contains { $0.lowercased().contains("dailies") })
    }

    func testDailyScoreNeedsTheWholeSetUnaided() {
        let day = DayKey(year: 2027, month: 1, day: 2)
        let set: [PuzzleKind] = [.sudoku, .maze]
        var log = DailyTimeLog()
        XCTAssertNil(log.record(day: day, tier: .beginner, kind: .sudoku, seconds: 50, typical: 100, aided: false, set: set))
        XCTAssertNil(log.record(day: day, tier: .beginner, kind: .sudoku, seconds: 1, typical: 100, aided: false, set: set),
                     "only the first solve counts")
        XCTAssertEqual(log.record(day: day, tier: .beginner, kind: .maze, seconds: 30, typical: 20, aided: false, set: set), 300)

        var aided = DailyTimeLog()
        _ = aided.record(day: day, tier: .easy, kind: .sudoku, seconds: 50, typical: 100, aided: true, set: set)
        XCTAssertNil(aided.record(day: day, tier: .easy, kind: .maze, seconds: 30, typical: 20, aided: false, set: set))
        XCTAssertEqual(FriendScores.context(for: day), 20270102)

        var restarted = DailyTimeLog()
        restarted.disqualify(day: day, tier: .medium, kind: .sudoku)
        XCTAssertNil(restarted.record(day: day, tier: .medium, kind: .sudoku, seconds: 1, typical: 100, aided: false, set: set))
        XCTAssertNil(restarted.record(day: day, tier: .medium, kind: .maze, seconds: 1, typical: 100, aided: false, set: set))
    }
}
