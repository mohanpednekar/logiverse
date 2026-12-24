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
    var pendingAd: String? = nil
    /// The board a paid hint was shown on and how far it is open. Showing its rule on the same
    /// board is free (CLAUDE.md: revealing the rest of an already-paid hint costs nothing).
    var hintEntries: [Int?]? = nil
    var hintDepth: HintDepth? = nil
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
    let undoPenalty: Double
    let nextUndoPenalty: Int
    let erasePenalties: [Int]
    let checkCount: Int
    let checkSeconds: Int
    let core: Int
    let capacity: Int
    let vault: Int
    let hint: String?
    let hintCells: [Int]
    /// How far the hint paid for on this board is open ("look" or "rule"), or nil if none is.
    let hintShown: String?
    let rules: [String]
    let solved: Int
    let best: Double?
    let unlocked: [String]
    let adCredit: Int?
}

func encode<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}

func unlocked(_ state: WebSave, _ difficulty: Difficulty) -> Bool {
    Difficulty.allCases.filter { $0 < difficulty }.allSatisfy { state.cleared.contains($0) }
}

func reply(_ state: WebSave, now: Date, error: String? = nil, hint: Hint? = nil, depth: HintDepth = .look,
           adCredit: Int? = nil) -> String {
    let s = state.session, b = state.bank.settled(at: now)
    let hintShown = s.flatMap { s -> String? in
        guard !s.completed, state.hintEntries == s.entries, let depth = state.hintDepth else { return nil }
        return depth == .rule ? "rule" : "look"
    }
    return (try? encode(WebReply(save: try encode(state), error: error,
        size: s?.puzzle.size ?? 0, entries: s?.entries ?? [], givens: s?.puzzle.givens ?? [],
        notes: s?.notes.map { $0.sorted() } ?? [], conflicts: s?.conflicts.sorted() ?? [],
        completed: s?.completed ?? false, started: state.started, canUndo: s?.canUndo ?? false,
        puzzleID: s?.puzzle.id, difficulty: s?.puzzle.difficulty.rawValue,
        elapsed: s?.elapsed ?? 0, undoPenalty: s?.undoPenaltySeconds ?? 0,
        nextUndoPenalty: s?.nextUndoPenaltySeconds ?? 0,
        erasePenalties: s.map { s in s.entries.indices.map { s.editPenaltySeconds($0, to: nil) } } ?? [], checkCount: s?.checkFinding?.count ?? 0, checkSeconds: s?.checkFinding?.seconds ?? 0,
        core: b.stored, capacity: b.capacity, vault: b.reserve,
        hint: hint?.text(at: depth), hintCells: hint?.cells(at: depth) ?? [], hintShown: hintShown,
        rules: PuzzleKind.sudoku.rules, solved: state.solved,
        best: s.flatMap { state.best[$0.puzzle.difficulty.rawValue] },
        unlocked: Difficulty.allCases.filter { unlocked(state, $0) }.map(\.rawValue), adCredit: adCredit))) ?? "{}"
}

struct WebCommand: Decodable {
    let type: String
    var seed: String? = nil
    var difficulty: String? = nil
    var cell: Int? = nil
    var value: Int? = nil
    var elapsed: Double? = nil
    var cost: Int? = nil
    var adID: String? = nil
}

func validSoloSession(_ s: GameSession) -> Bool {
    let validValues: (Int?) -> Bool = { $0.map { (1...9).contains($0) } ?? true }
    let validNotes: (Set<Int>) -> Bool = { $0.allSatisfy { (1...9).contains($0) } }
    guard s.puzzle.kind == .sudoku, s.puzzle.size == 9,
          s.dailyDay == nil, s.packLevel == nil, s.leagueAttempt == nil,
          s.puzzle.givens.count == 81, s.puzzle.solution.count == 81,
          s.entries.count == 81, s.notes.count == 81,
          s.puzzle.givens.allSatisfy(validValues), s.puzzle.solution.allSatisfy({ (1...9).contains($0) }),
          s.entries.allSatisfy(validValues), s.notes.allSatisfy(validNotes),
          zip(s.puzzle.givens, s.entries).allSatisfy({ $0.0 == nil || $0.0 == $0.1 }),
          s.history.allSatisfy({ (0..<81).contains($0.cell) && s.puzzle.givens[$0.cell] == nil && validValues($0.oldValue) && validNotes($0.oldNotes) }),
          s.hintsUsed >= 0, s.checksUsed >= 0, s.elapsed.isFinite, s.elapsed >= 0 else { return false }
    return true
}

@JS func sudokuCommand(_ saved: String, _ command: String, _ timestamp: Double) -> String {
    guard timestamp.isFinite, timestamp >= 0, timestamp < 4102444800 else { return "{}" }
    let now = Date(timeIntervalSince1970: timestamp)
    var state: WebSave
    if saved.isEmpty { state = WebSave(bank: TokenBank(since: now)) }
    else {
        // A malformed private pending edit index must never reach GameSession.
        let raw = (try? JSONSerialization.jsonObject(with: Data(saved.utf8))) as? [String: Any]
        if let pending = (raw?["session"] as? [String: Any])?["pendingCells"] as? [Int], !pending.allSatisfy({ (0..<81).contains($0) }) { return "{}" }
        guard let decoded = try? JSONDecoder().decode(WebSave.self, from: Data(saved.utf8)),
              decoded.schema == 1, decoded.bank.plan == .standard, decoded.bank.leagueBonus == 0,
              (0...TokenBank.capacity).contains(decoded.bank.stored), decoded.bank.purchased == 0, decoded.bank.earned == 0,
              decoded.bank.since.timeIntervalSince1970.isFinite, decoded.solved >= 0,
              decoded.session.map(validSoloSession) ?? true else { return "{}" }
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
    // Authorize a single provider placement at the actual shortfall boundary.
    // A naturally refilled Photon while the video plays cannot invalidate it.
    if c.type == "adReset" {
        state.pendingAd = nil
        return reply(state, now: now)
    }
    if c.type == "adAuthorize" {
        guard let id = c.adID, UUID(uuidString: id) != nil,
              state.pendingAd == nil, let cost = c.cost, (1...3).contains(cost),
              state.bank.canOfferAd(for: cost, at: now)
        else { return reply(state, now: now, error: "Reserve or Core can cover this action") }
        state.pendingAd = id
        return reply(state, now: now)
    }
    if c.type == "adCancel" || c.type == "adViewed" {
        guard let id = c.adID, state.pendingAd == id
        else { return reply(state, now: now, error: "No matching ad placement") }
        state.pendingAd = nil
        if c.type == "adViewed" {
            let previous = state.bank.stored
            state.bank = state.bank.addingAdTokens(at: now)
            return reply(state, now: now, adCredit: state.bank.stored - previous)
        }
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
        state.hintEntries = nil
        state.hintDepth = nil
        return reply(state, now: now)
    }
    guard var session = state.session, !session.completed else { return reply(state, now: now, error: "No active puzzle") }
    if let elapsed = c.elapsed, elapsed.isFinite, state.started {
        session.elapsed = max(session.elapsed, min(max(elapsed, 0), 31_536_000))
    }
    var hint: Hint?
    var depth = HintDepth.look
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
        if state.hintEntries == session.entries, state.hintDepth == .rule {
            // Already fully open: show it again, at no cost.
            depth = .rule
        } else if state.hintEntries == session.entries, state.hintDepth == .look {
            // The same board, so the same hint: open its rule without charging again.
            session.recordHint(deepening: true)
            state.hintDepth = .rule
            depth = .rule
        } else {
            guard let bank = state.bank.spending(TokenBank.perHint, at: now) else {
                return reply(state, now: now, error: "Not enough Core Photons")
            }
            state.bank = bank; session.recordHint()
            state.hintEntries = session.entries
            state.hintDepth = .look
        }
        hint = next
    case "check":
        guard let bank = state.bank.spending(TokenBank.perCheck, at: now) else {
            return reply(state, now: now, error: "Not enough Core Photons")
        }
        state.bank = bank; session.check()
    case "fix": _ = session.takeBackMistakes()
    default: return reply(state, now: now, error: "Unknown command")
    }
    if session.completed {
        state.solved += 1
        let difficulty = session.puzzle.difficulty
        state.cleared.insert(difficulty)
        let key = difficulty.rawValue
        if session.hintsUsed == 0 && session.checksUsed == 0,
           state.best[key].map({ session.effectiveElapsed < $0 }) ?? true { state.best[key] = session.effectiveElapsed }
    }
    state.session = session
    return reply(state, now: now, hint: hint, depth: depth)
}

@JS func webEngineSmoke() -> String {
    let puzzle = PuzzleGenerator.generate(kind: .sudoku, difficulty: .beginner, seed: 42)
    return (try? encode(["valid": String(PuzzleValidator.validate(puzzle).isValid),
        "size": String(puzzle.size), "packCount": String(PackCatalog.bundled.packs.count),
        "kindCount": String(PuzzleKind.allCases.count), "id": puzzle.id])) ?? "{}"
}
