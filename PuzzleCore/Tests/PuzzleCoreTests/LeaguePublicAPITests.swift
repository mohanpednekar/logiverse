import PuzzleCore
import XCTest

/// The app imports PuzzleCore normally, not with @testable. In particular its deterministic
/// promotion fixture must be able to instantiate this public engine model.
final class LeaguePublicAPITests: XCTestCase {
    func testPublicRivalInitializer() {
        let rival = LeagueRival(name: "Sample", days: [300, 300, 300, 300, 300, 300, 300])
        XCTAssertEqual(rival.name, "Sample")
        XCTAssertEqual(rival.seconds(throughDay: 7), 2100)
    }
}
