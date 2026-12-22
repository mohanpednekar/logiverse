import XCTest
@testable import PuzzleCore

/// Lunar (internally `beginner`), the gentlest of the five levels, sits below Solar (`easy`):
/// never a bigger board, and number grids start with more of the answer filled in.
final class BeginnerTests: XCTestCase {
    func testBeginnerIsTheLowestTier() {
        XCTAssertEqual(Difficulty.allCases.count, 5)
        XCTAssertEqual(Difficulty.allCases.first, .beginner)
        XCTAssertEqual(Difficulty.allCases, Difficulty.allCases.sorted())
        XCTAssertLessThan(Difficulty.beginner, .easy)
    }

    func testNumberGridsFillInAThirdOfEasysGaps() {
        for kind in PuzzleGenerator.beginnerFillsKinds {
            for seed in UInt64(1)...6 {
                let easy = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: seed)
                let beginner = PuzzleGenerator.generate(kind: kind, difficulty: .beginner, seed: seed)
                XCTAssertEqual(beginner.difficulty, .beginner)
                XCTAssertEqual(beginner.size, easy.size, "\(kind)")
                XCTAssertEqual(beginner.solution, easy.solution, "\(kind) \(seed)")
                let gaps = easy.givens.filter { $0 == nil }.count
                let filled = beginner.givens.compactMap { $0 }.count - easy.givens.compactMap { $0 }.count
                XCTAssertEqual(filled, (gaps + 2) / 3, "\(kind) \(seed)")
                for i in easy.givens.indices where easy.givens[i] != nil {
                    XCTAssertEqual(beginner.givens[i], easy.givens[i], "\(kind) keeps Easy's numbers")
                }
            }
        }
    }

    func testOtherTypesAreNeverHarderThanEasy() {
        for kind in PuzzleKind.allCases where !PuzzleGenerator.beginnerFillsKinds.contains(kind) {
            let easy = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 3)
            let beginner = PuzzleGenerator.generate(kind: kind, difficulty: .beginner, seed: 3)
            XCTAssertLessThanOrEqual(beginner.size, easy.size, "\(kind)")
        }
        XCTAssertLessThan(Maze.size(for: .beginner), Maze.size(for: .easy))
        XCTAssertLessThan(Queens.size(for: .beginner), Queens.size(for: .easy))
        XCTAssertLessThan(TowerOfHanoi.shape(for: .beginner).discs, TowerOfHanoi.shape(for: .easy).discs)
        XCTAssertLessThan(PegSolitaire.shape(for: .beginner).jumps, PegSolitaire.shape(for: .easy).jumps)
        XCTAssertGreaterThan(Sowing.shape(for: .beginner).slack, Sowing.shape(for: .easy).slack)
        XCTAssertGreaterThan(WaterJugs.shape(for: .beginner).slack, WaterJugs.shape(for: .easy).slack)
    }

    func testBeginnerIsFreeEverywhere() {
        let policy = AccessPolicy(rules: .bundled, entitlements: .init())
        XCTAssertEqual(policy.access(to: .beginner), .free)
    }

    func testLevelsHaveCosmicNames() {
        XCTAssertEqual(Difficulty.allCases.map(\.displayName), ["Lunar", "Solar", "Stellar", "Galactic", "Cosmic"])
    }
}
