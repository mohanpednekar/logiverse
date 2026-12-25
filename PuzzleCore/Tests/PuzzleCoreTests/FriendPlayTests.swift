import XCTest
@testable import PuzzleCore

final class FriendPlayTests: XCTestCase {
    private let sudoku = SharedPuzzle(kind: .sudoku, difficulty: .easy, seed: 7)

    func testASharedRecipeRebuildsTheSamePuzzle() {
        for kind in PuzzleKind.releasedKindsV1 {
            let original = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 41)
            XCTAssertEqual(SharedPuzzle(sharing: original)?.puzzle(), original, "\(kind)")
        }
        let large = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .easy, seed: 3, size: 5)
        XCTAssertEqual(SharedPuzzle(sharing: large)?.puzzle(), large)
    }

    func testPaidLevelsAndUnknownVersionsAreRefused() {
        XCTAssertNil(SharedPuzzle(sharing: PuzzleGenerator.generate(kind: .maze, difficulty: .hard, seed: 1)))
        XCTAssertNil(SharedPuzzle(kind: .maze, difficulty: .expert, seed: 1).puzzle())
        XCTAssertNil(SharedPuzzle(kind: .maze, difficulty: .easy, seed: 1, version: 99).puzzle())
        XCTAssertNil(SharedPuzzle(kind: .sudoku, difficulty: .easy, seed: 1, size: 50).puzzle())
    }

    func testARaceGoesToTheFasterSolve() throws {
        var match = FriendMatch.race(sudoku, from: "a")
        try match.record(.init(seconds: 90, solved: true), by: "a")
        XCTAssertThrowsError(try match.record(.init(seconds: 1, solved: true), by: "a"), "the first time stands")
        var received = try FriendMatch.decode(urlValue: match.urlValue())
        XCTAssertEqual(received, match)
        try received.record(.init(seconds: 80, solved: true), by: "b")
        XCTAssertTrue(received.isFinished)
        XCTAssertEqual(received.winner, "b")
        XCTAssertThrowsError(try received.record(.init(seconds: 1, solved: true), by: "c"))
    }

    func testAskingAFriendCarriesTheBoardAndReturnsADirection() throws {
        let puzzle = sudoku.puzzle()!
        var match = FriendMatch.help(sudoku, from: "a", board: puzzle.startEntries)
        XCTAssertFalse(match.isFinished)
        XCTAssertThrowsError(try match.answer(FriendHint(area: .row, index: 0), by: "a"))
        XCTAssertThrowsError(try match.answer(FriendHint(area: .row, index: 40), by: "b"))
        try match.answer(FriendHint(area: .box, index: 4), by: "b")
        XCTAssertEqual(try FriendMatch.decode(match.encoded()), match)
        XCTAssertEqual(match.hint?.text(for: puzzle), "Look at the centre box.")
        XCTAssertEqual(match.hint?.cells(for: puzzle).count, 9)
    }

    func testRubbishIsRefused() {
        XCTAssertThrowsError(try FriendMatch.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try FriendMatch.decode(Data(count: 10_000)))
        let short = FriendMatch.help(sudoku, from: "a", board: [1, 2])
        XCTAssertThrowsError(try FriendMatch.decode(short.encoded()))
    }

    func testBoardInputMatchesTheGame() {
        let session = GameSession(puzzle: sudoku.puzzle()!)
        let empty = session.puzzle.givens.firstIndex(of: nil)!
        var input = BoardInput()
        XCTAssertNil(input.tap(empty, on: session))
        let action = input.enter(session.puzzle.solution[empty], on: session)
        XCTAssertEqual(action, .set(cell: empty, value: session.puzzle.solution[empty]))
        XCTAssertEqual(action?.played(on: session)?.entries[empty], session.puzzle.solution[empty])
        XCTAssertNil(CanonicalBoardAction.hint.played(on: session), "friend play has no aids")
    }

    func testARaceStartsTogetherAndTheFirstFinishWins() {
        var a = LiveRace(me: "a", opponent: "b", offer: sudoku)
        var b = LiveRace(me: "b", opponent: "a", offer: SharedPuzzle(kind: .maze, difficulty: .easy, seed: 2))
        XCTAssertEqual(b.receive(.hello(version: LiveRace.version)), [])
        let start = a.receive(.hello(version: LiveRace.version))
        XCTAssertEqual(start, [.start(sudoku)])
        _ = b.receive(start[0])
        XCTAssertEqual(b.puzzle, sudoku)
        let finish = b.finish(seconds: 40)
        _ = a.receive(finish[0])
        XCTAssertNil(a.outcome, "a may still finish with a better time")
        _ = b.receive(a.finish(seconds: 55)[0])
        XCTAssertEqual(a.outcome, .lost)
        XCTAssertEqual(b.outcome, .won)
    }

    func testAPostedTimeSurvivesTheOtherPlayerLeaving() {
        var a = LiveRace(me: "a", opponent: "b", offer: sudoku)
        _ = a.receive(.hello(version: LiveRace.version))
        _ = a.receive(.finished(seconds: 30))
        a.disconnected()
        XCTAssertNil(a.outcome)
        _ = a.finish(seconds: 40)
        XCTAssertEqual(a.outcome, .lost)
    }

    func testARaceThatNeverStartedHasNoWinnerAndSillyTimesAreIgnored() {
        var a = LiveRace(me: "a", opponent: "b", offer: sudoku)
        a.disconnected()
        XCTAssertTrue(a.isUnanswered)
        XCTAssertNil(a.outcome)
        var b = LiveRace(me: "a", opponent: "b", offer: sudoku)
        _ = b.receive(.hello(version: LiveRace.version))
        _ = b.receive(.finished(seconds: .max))
        XCTAssertNil(b.theirSeconds)
    }

    func testLeavingARaceForfeitsIt() {
        var a = LiveRace(me: "a", opponent: "b", offer: sudoku)
        _ = a.receive(.hello(version: LiveRace.version))
        a.disconnected()
        XCTAssertEqual(a.outcome, .won)
    }

    /// Delivers everything everyone sends, in order, until it goes quiet.
    private func deliver(_ messages: [GroupSolve.Message], from sender: String,
                         to group: inout [String: GroupSolve]) {
        var queue = messages.map { (sender, $0) }
        while !queue.isEmpty {
            let (from, message) = queue.removeFirst()
            for id in group.keys.sorted() where id != from {
                queue += group[id]!.receive(message, from: from).map { (id, $0) }
            }
        }
    }

    func testABoardStartedAfreshGivesWayToTheFirstOne() {
        var holder = GroupSolve(me: "z", puzzle: sudoku, starting: true)!
        var late = GroupSolve(me: "a", puzzle: sudoku, starting: false)!
        _ = late.setPlayers(["z"])
        late.restart()
        XCTAssertTrue(late.isInCharge && late.isProvisional)
        let puzzle = sudoku.puzzle()!
        let cell = puzzle.givens.indices.first { puzzle.givens[$0] == nil }!
        _ = holder.setPlayers(["a"])
        let sent = holder.play(.set(cell: cell, value: puzzle.solution[cell]))
        var group = ["a": late, "z": holder]
        deliver(sent, from: "z", to: &group)
        XCTAssertFalse(group["a"]!.isProvisional)
        XCTAssertTrue(group["a"]!.isSynced)
        XCTAssertEqual(group["a"]!.session.entries, group["z"]!.session.entries)
        XCTAssertTrue(group["z"]!.isInCharge)
    }

    func testAQuietFirstBoardStillWinsWhenTheFreshOneMoves() {
        var holder = GroupSolve(me: "z", puzzle: sudoku, starting: true)!
        var late = GroupSolve(me: "a", puzzle: sudoku, starting: false)!
        _ = late.setPlayers(["z"])
        _ = holder.setPlayers(["a"])
        late.restart()
        let puzzle = sudoku.puzzle()!
        let cell = puzzle.givens.indices.first { puzzle.givens[$0] == nil }!
        let sent = late.play(.set(cell: cell, value: puzzle.solution[cell]))
        var group = ["a": late, "z": holder]
        deliver(sent, from: "a", to: &group)
        XCTAssertFalse(group["a"]!.isProvisional)
        XCTAssertEqual(group["a"]!.session.entries, group["z"]!.session.entries)
        XCTAssertNil(group["z"]!.session.entries[cell])
    }

    func testAGroupKeepsOneBoardAsPlayersComeAndGo() {
        var group = ["m": GroupSolve(me: "m", puzzle: sudoku, starting: true)!]
        let puzzle = sudoku.puzzle()!
        let empty = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
        func play(_ id: String, _ cell: Int) {
            let sent = group[id]!.play(.set(cell: cell, value: puzzle.solution[cell]))
            deliver(sent, from: id, to: &group)
        }
        play("m", empty[0])

        // "a" sorts first but joins later, so "m" stays in charge.
        group["a"] = GroupSolve(me: "a", puzzle: sudoku, starting: false)!
        _ = group["m"]!.setPlayers(["a", "m"])
        deliver(group["a"]!.setPlayers(["a", "m"]), from: "a", to: &group)
        XCTAssertTrue(group["a"]!.isSynced)
        XCTAssertEqual(group["a"]!.session.entries, group["m"]!.session.entries)
        XCTAssertTrue(group["m"]!.isInCharge)
        XCTAssertFalse(group["a"]!.isInCharge)

        play("a", empty[1])
        XCTAssertEqual(group["m"]!.session.entries[empty[1]], puzzle.solution[empty[1]])
        XCTAssertEqual(group["a"]!.session.entries, group["m"]!.session.entries)

        group["m"] = nil
        _ = group["a"]!.setPlayers(["a"])
        XCTAssertTrue(group["a"]!.isInCharge)
        play("a", empty[2])
        XCTAssertEqual(group["a"]!.sequence, 3)
    }
}
