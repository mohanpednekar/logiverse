import XCTest
@testable import PuzzleCore

/// Past dailies and pack levels are rebuilt from their seeds, never stored, so a generator
/// change must not alter a puzzle anyone may already have played. These fingerprints pin them.
///
/// If this fails after a generator change, don't update the numbers: keep the old generator
/// reachable under its version (see `DailyChallenge.generatorHistory`) and start the new one
/// on a day nobody has played yet. Only add new pins, never edit existing ones.
final class DailyPinTests: XCTestCase {
    /// Launch day and a weekend (Hard) day, for every kind, plus the first level of each pack.
    static let pinned: [String: UInt64] = [:]

    static func cases() -> [(String, Puzzle)] {
        var result: [(String, Puzzle)] = []
        for day in [DayKey(year: 2026, month: 12, day: 21), DayKey(year: 2026, month: 12, day: 26)] {
            for kind in PuzzleKind.allCases {
                result.append(("daily \(day) \(kind.rawValue)", DailyChallenge.puzzle(for: kind, day: day)))
            }
        }
        for pack in PackCatalog.bundled.packs {
            if let level = pack.level(0) { result.append(("pack \(pack.id) 1", level.puzzle())) }
        }
        return result
    }

    func testPastPuzzlesNeverChange() {
        var computed: [(String, UInt64)] = []
        var mismatches: [String] = []
        for (name, puzzle) in Self.cases() {
            let value = Self.fingerprint(puzzle)
            computed.append((name, value))
            if let pinned = Self.pinned[name], pinned != value { mismatches.append(name) }
        }
        let missing = computed.filter { Self.pinned[$0.0] == nil }
        if !missing.isEmpty {
            // New cases: print the literal to paste into `pinned`.
            let lines = missing.map { "        \"\($0.0)\": \($0.1)," }.joined(separator: "\n")
            XCTFail("Unpinned puzzles. Add these to DailyPinTests.pinned:\nPINS-BEGIN\n\(lines)\nPINS-END")
        }
        XCTAssertEqual(mismatches, [], "Puzzles changed: version the generator instead of editing pins")
    }

    /// A stable 64-bit summary of everything a player sees, the same on every platform.
    static func fingerprint(_ p: Puzzle) -> UInt64 {
        var text = "\(p.kind.rawValue)|\(p.difficulty.rawValue)|\(p.size)|"
        text += p.givens.map { $0.map(String.init) ?? "." }.joined(separator: ",") + "|"
        text += p.solution.map(String.init).joined(separator: ",") + "|"
        text += p.inequalities.map { "\($0.less)<\($0.greater)" }.joined(separator: ",") + "|"
        text += p.rowClues.map { $0.map(String.init).joined(separator: " ") }.joined(separator: ",") + "|"
        text += p.columnClues.map { $0.map(String.init).joined(separator: " ") }.joined(separator: ",") + "|"
        text += (p.layout ?? []).map(String.init).joined(separator: ",")
        return Seeds.code(for: text)
    }
}
