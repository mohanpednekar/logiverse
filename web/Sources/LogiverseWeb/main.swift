import Foundation
import PuzzleCore
import JavaScriptKit

struct WebSave: Codable {
    var schema = 1
    var bank: TokenBank
    var session: GameSession? = nil
    var started = false
    var best: [String: Double] = [:]
    var cleared: Set<Difficulty> = []
    var solved = 0
    var attempted = Set<String>()
}

struct WebReply: Encodable {
    let save: String
    let error: String?
    let size: Int
    let entries: [Int?]
    let givens: [Int?]
    let notes: [[Int]]
    let conflicts: [Int]
    let completed: Bool
    let started: Bool
    let canUndo: Bool
    let puzzleID: String?
    let difficulty: String?
    let elapsed: Double
    let core: Int
    let capacity: Int
    let vault: Int
    let hint: String?
    let hintCells: [Int]
    let solved: Int
    let best: Double?
    let unlocked: [String]
}

func encode<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}

func unlocked(_ state: WebSave, _ difficulty: Difficulty) -> Bool {
    Difficulty.allCases.filter { $0 < difficulty }.allSatisfy { state.cleared.contains($0) }
}

func reply(_ state: WebSave, now: Date, error: String? = nil, hint: Hint? = nil) -> String {
    let s = state.session, b = state.bank.settled(at: now)
    return (try? encode(WebReply(save: try encode(state), error: error,
        size: s?.puzzle.size ?? 0, entries: s?.entries ?? [], givens: s?.puzzle.givens ?? [],
        notes: s?.notes.map { $0.sorted() } ?? [], conflicts: s?.conflicts.sorted() ?? [],
        completed: s?.completed ?? false, started: state.started, canUndo: s?.canUndo ?? false,
        puzzleID: s?.puzzle.id, difficulty: s?.puzzle.difficulty.rawValue,
        elapsed: s?.elapsed ?? 0, core: b.stored, capacity: b.capacity, vault: b.reserve,
        hint: hint?.look, hintCells: hint?.area ?? [], solved: state.solved,
        best: s.flatMap { state.best[$0.puzzle.difficulty.rawValue] },
        unlocked: Difficulty.allCases.filter { unlocked(state, $0) }.map(\.rawValue)))) ?? "{}"
}

struct WebCommand: Decodable {
    let type: String
    var seed: String? = nil
    var difficulty: String? = nil
    var cell: Int? = nil
    var value: Int? = nil
    var elapsed: Double? = nil
    var cost: Int? = nil
}

@JS func sudokuCommand(_ saved: String, _ command: String, _ timestamp: Double) -> String {
    guard timestamp.isFinite, timestamp >= 0, timestamp < 4102444800 else { return "{}" }
    let now = Date(timeIntervalSince1970: timestamp)
    var state: WebSave
    if saved.isEmpty { state = WebSave(bank: TokenBank(since: now)) }
    else {
        guard let decoded = try? JSONDecoder().decode(WebSave.self, from: Data(saved.utf8)),
              decoded.schema == 1, decoded.bank.plan == .standard, decoded.bank.leagueBonus == 0,
              (0...TokenBank.capacity).contains(decoded.bank.stored), decoded.bank.purchased == 0,
              decoded.bank.since.timeIntervalSince1970.isFinite, decoded.solved >= 0,
              decoded.session.map({
                  $0.puzzle.kind == .sudoku && $0.puzzle.size == 9 &&
                  $0.puzzle.givens.count == 81 && $0.puzzle.solution.count == 81 &&
                  $0.entries.count == 81 && $0.notes.count == 81 &&
                  $0.history.allSatisfy { (0..<81).contains($0.cell) } &&
                  $0.elapsed.isFinite && $0.elapsed >= 0
              }) ?? true else { return "{}" }
        state = decoded
    }
    guard let c = try? JSONDecoder().decode(WebCommand.self, from: Data(command.utf8)) else {
        return reply(state, now: now, error: "Invalid command")
    }
    state.bank = state.bank.settled(at: now)
    if c.type == "view" { return reply(state, now: now) }
    if c.type == "refill" {
        if let next = state.bank.refillingFromReserve(at: now) { state.bank = next }
        return reply(state, now: now)
    }
    // Called only on completed, explicitly requested demo ads. This is a local
    // solo economy, not a purchase receipt or competitive record.
    if c.type == "adViewed" {
        guard let cost = c.cost, (1...3).contains(cost), state.bank.canOfferAd(for: cost, at: now)
        else { return reply(state, now: now, error: "Reserve or Core can cover this action") }
        state.bank = state.bank.addingAdTokens(at: now)
        return reply(state, now: now)
    }
    if c.type == "start" {
        guard let seedString = c.seed, let seed = UInt64(seedString),
              let difficultyString = c.difficulty, let difficulty = Difficulty(rawValue: difficultyString),
              unlocked(state, difficulty) else { return reply(state, now: now, error: "Clear the previous difficulty first") }
        if let active = state.session, !active.completed { return reply(state, now: now, error: "Finish the current puzzle first") }
        let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: difficulty, seed: seed)
        guard PuzzleValidator.validate(puzzle).isValid else { return reply(state, now: now, error: "Invalid generated puzzle") }
        let cost = AccessPolicy(entitlements: .none).attemptCost(difficulty, retry: state.attempted.contains(puzzle.id))
        guard let next = state.bank.spending(cost, at: now) else { return reply(state, now: now, error: "Not enough Core Photons") }
        state.bank = next
        state.attempted.insert(puzzle.id)
        state.session = GameSession(puzzle: puzzle)
        state.started = false
        return reply(state, now: now)
    }
    guard var session = state.session, !session.completed else { return reply(state, now: now, error: "No active puzzle") }
    if let elapsed = c.elapsed, elapsed.isFinite, state.started {
        session.elapsed = max(session.elapsed, min(max(elapsed, 0), 31_536_000))
    }
    var hint: Hint?
    switch c.type {
    case "tick": break
    case "set", "note":
        guard let cell = c.cell, (0..<81).contains(cell),
              c.value.map({ (1...9).contains($0) }) ?? true else { return reply(state, now: now, error: "Invalid cell") }
        let changed: Bool
        if c.type == "set" { changed = session.set(cell, to: c.value) }
        else if let value = c.value { changed = session.toggleNote(value, at: cell) }
        else { changed = false }
        if changed { state.started = true }
    case "undo": _ = session.undo()
    case "hint":
        guard let next = session.nextHint else { return reply(state, now: now, error: "No hint available") }
        guard let bank = state.bank.spending(TokenBank.perHint, at: now) else {
            return reply(state, now: now, error: "Not enough Core Photons")
        }
        state.bank = bank; session.recordHint(); hint = next
    case "check":
        guard let bank = state.bank.spending(TokenBank.perCheck, at: now) else {
            return reply(state, now: now, error: "Not enough Core Photons")
        }
        state.bank = bank; _ = session.clearMistakes()
    default: return reply(state, now: now, error: "Unknown command")
    }
    if session.completed {
        state.solved += 1
        let difficulty = session.puzzle.difficulty
        state.cleared.insert(difficulty)
        let key = difficulty.rawValue
        if session.hintsUsed == 0 && session.checksUsed == 0,
           state.best[key].map({ session.elapsed < $0 }) ?? true { state.best[key] = session.elapsed }
    }
    state.session = session
    return reply(state, now: now, hint: hint)
}

@JS func webEngineSmoke() -> String {
    let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
    return (try? encode(["valid": String(PuzzleValidator.validate(puzzle).isValid),
        "size": String(puzzle.size), "packCount": String(PackCatalog.bundled.packs.count),
        "kindCount": String(PuzzleKind.allCases.count), "id": puzzle.id])) ?? "{}"
}
