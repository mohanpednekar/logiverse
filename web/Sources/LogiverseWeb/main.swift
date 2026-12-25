import Foundation
import PuzzleCore
import JavaScriptKit

struct WebSave: Codable {
    var schema = 2
    var bank: TokenBank
    var session: GameSession? = nil
    var started = false
    var best: [String: Double] = [:]
    var cleared: Set<Difficulty> = []
    var clearedByKind: [String: Set<Difficulty>]? = nil
    var regionCode: String? = nil
    var selectedKind: PuzzleKind? = nil
    var mode: String? = nil
    var daily: WebDailyProgress? = nil
    var selectedDay: DayKey? = nil
    var today: DayKey? = nil
    var suspended: [String: WebSuspended]? = nil
    var bestByKind: [String: Double]? = nil
    var solved = 0
    var attempted = Set<String>()
    var pendingAd: String? = nil
    /// The board a paid hint was shown on and how far it is open. Showing its rule on the same
    /// board is free (CLAUDE.md: revealing the rest of an already-paid hint costs nothing).
    var hintEntries: [Int?]? = nil
    var hintDepth: HintDepth? = nil
}

struct WebSuspended: Codable {
    let session: GameSession
    let started: Bool
    let hintEntries: [Int?]?
    let hintDepth: HintDepth?
}
struct WebResume: Encodable {
    let id: String
    let name: String
    let difficulty: String
    let day: String?
}
func resumeKey(_ s: GameSession) -> String {
    if let day = s.dailyDay { return "daily|\(day.description)|\(s.puzzle.kind.rawValue)|\(s.puzzle.difficulty.rawValue)" }
    return "explore|\(s.puzzle.id)"
}
struct WebKind: Encodable {
    let id: String
    let name: String
    let credit: String?
}
struct WebReply: Encodable {
    let kind: String
    let kindName: String
    let catalog: [WebKind]
    let mode: String
    let daily: WebDailySummary?
    let resume: [WebResume]
    let activeDay: String?
    let symbols: [Int]
    let usesNumberPad: Bool
    let moveBased: Bool
    let layout: [Int]
    let inequalities: [Inequality]
    let cages: [Cage]
    let rowClues: [[Int]]
    let columnClues: [[Int]]
    let pieces: [[[Int]]]
    let magicConstant: Int?
    let target: [Int]
    let litCells: [Int]
    let legalMoves: [PuzzleMove]
    let movesLeft: Int?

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

func cleared(_ state: WebSave, _ kind: PuzzleKind) -> Set<Difficulty> {
    kind == .sudoku ? state.cleared : state.clearedByKind?[kind.rawValue] ?? []
}
func unlocked(_ state: WebSave, _ kind: PuzzleKind, _ difficulty: Difficulty) -> Bool {
    Difficulty.allCases.filter { $0 < difficulty }.allSatisfy { cleared(state, kind).contains($0) }
}
func reply(_ state: WebSave, now: Date, error: String? = nil, hint: Hint? = nil, depth: HintDepth = .look,
           adCredit: Int? = nil, selectedKind: PuzzleKind? = nil) -> String {
    let s = state.session, b = state.bank.settled(at: now)
    let kind = s?.puzzle.kind ?? selectedKind ?? state.selectedKind ?? .sudoku
    let p = s?.puzzle
    let mode = s.flatMap { $0.dailyDay != nil ? "today" : nil } ?? state.mode ?? "explore"
    let daily: WebDailySummary? = mode == "today" && s?.completed != false ? state.daily.flatMap { progress in
        state.today.map { today in WebDailySummary(progress, day: state.selectedDay ?? today, today: today, region: state.regionCode) }
    } : nil
    let suspended = (state.suspended ?? [:]).sorted { $0.key < $1.key }.map { key, saved in
        WebResume(id: key, name: saved.session.puzzle.kind.displayName(regionCode: state.regionCode),
            difficulty: saved.session.puzzle.difficulty.displayName, day: saved.session.dailyDay?.description)
    }
    let target: [Int]
    switch p?.kind {
    case .pegSolitaire: target = p?.solution.firstIndex(of: 1).map { [$0] } ?? []
    case .waterJugs: target = p.map { Array($0.solution.prefix(3)) } ?? []
    default: target = []
    }
    let hintShown = s.flatMap { s -> String? in
        guard !s.completed, state.hintEntries == s.entries, let depth = state.hintDepth else { return nil }
        return depth == .rule ? "rule" : "look"
    }
    return (try? encode(WebReply(kind: kind.rawValue, kindName: kind.displayName(regionCode: state.regionCode),
        catalog: PuzzleKind.allCases.map { WebKind(id: $0.rawValue, name: $0.displayName(regionCode: state.regionCode), credit: $0.credit) },
        mode: mode, daily: daily, resume: suspended, activeDay: s?.dailyDay?.description,
        symbols: p?.symbols ?? [], usesNumberPad: kind.usesNumberPad, moveBased: kind.isMoveBased,
        layout: p?.layout ?? [], inequalities: p?.inequalities ?? [], cages: p?.cages ?? [],
        rowClues: p?.rowClues ?? [], columnClues: p?.columnClues ?? [],
        pieces: p?.shapePieces.map { $0.map { [$0.row, $0.column] } } ?? [],
        magicConstant: p?.magicConstant, target: target,
        litCells: s.map { Rules.litCells(in: $0.puzzle, entries: $0.entries).sorted() } ?? [], legalMoves: s?.legalMoves ?? [], movesLeft: s?.movesLeft,
        save: try encode(state), error: error,
        size: s?.puzzle.size ?? 0, entries: s?.entries ?? [], givens: s?.puzzle.givens ?? [],
        notes: s?.notes.map { $0.sorted() } ?? [], conflicts: s?.conflicts.sorted() ?? [],
        completed: s?.completed ?? false, started: state.started, canUndo: s?.canUndo ?? false,
        puzzleID: s?.puzzle.id, difficulty: s?.puzzle.difficulty.rawValue,
        elapsed: s?.elapsed ?? 0, undoPenalty: s?.undoPenaltySeconds ?? 0,
        nextUndoPenalty: s?.nextUndoPenaltySeconds ?? 0,
        erasePenalties: s.map { s in s.entries.indices.map { s.editPenaltySeconds($0, to: nil) } } ?? [], checkCount: s?.checkFinding?.count ?? 0, checkSeconds: s?.checkFinding?.seconds ?? 0,
        core: b.stored, capacity: b.capacity, vault: b.reserve,
        hint: hint?.text(at: depth), hintCells: hint?.cells(at: depth) ?? [], hintShown: hintShown,
        rules: kind.rules, solved: state.solved,
        best: s.flatMap { $0.puzzle.kind == .sudoku ? state.best[$0.puzzle.difficulty.rawValue] : state.bestByKind?["\($0.puzzle.kind.rawValue)-\($0.puzzle.difficulty.rawValue)"] },
        unlocked: Difficulty.allCases.filter { unlocked(state, kind, $0) }.map(\.rawValue), adCredit: adCredit))) ?? "{}"
}

struct WebCommand: Decodable {
    let type: String
    var region: String? = nil
    var today: Int? = nil
    var day: Int? = nil
    var mode: String? = nil
    var playerSeed: String? = nil
    var resumeID: String? = nil
    var kind: String? = nil
    var to: Int? = nil
    var seed: String? = nil
    var difficulty: String? = nil
    var cell: Int? = nil
    var cells: [Int]? = nil
    var gestureElapsed: Double? = nil
    var value: Int? = nil
    var elapsed: Double? = nil
    var cost: Int? = nil
    var adID: String? = nil
}

// Cache only deterministic, regenerated puzzle metadata. Never trust a board from browser storage.
nonisolated(unsafe) private var verifiedPuzzle: Puzzle?
func validSoloSession(_ s: GameSession) -> Bool {
    let p = s.puzzle
    guard (1...20).contains(p.size), s.packLevel == nil, s.leagueAttempt == nil,
          s.entries.count == p.cellCount, s.notes.count == p.cellCount else { return false }
    if verifiedPuzzle != p {
        if let day = s.dailyDay {
            guard (1970...2100).contains(day.year), (1...12).contains(day.month),
                  (1...31).contains(day.day), DayKey(dayNumber: day.dayNumber) == day else { return false }
        }
        let reference = s.dailyDay.map { DailyChallenge.puzzle(for: p.kind, day: $0, tier: p.difficulty) }
            ?? PuzzleGenerator.generate(kind: p.kind, difficulty: p.difficulty, seed: p.seed)
        guard reference == p else { return false }
        verifiedPuzzle = p
    }
    let symbols = Set(p.symbols)
    let validValues: (Int?) -> Bool = { $0.map { p.kind.isMoveBased ? (0...32).contains($0) : symbols.contains($0) } ?? true }
    let validNotes: (Set<Int>) -> Bool = { $0.allSatisfy { p.symbols.contains($0) } && (p.kind.usesNumberPad || $0.isEmpty) }
    return zip(p.givens, s.entries).allSatisfy { pair in
        pair.0.map { $0 == pair.1 } ?? validValues(pair.1)
    } && s.notes.allSatisfy(validNotes)
        && s.history.count <= 100_000 && s.history.allSatisfy { (0...1_000_000).contains($0.group) && (0..<p.cellCount).contains($0.cell) && p.givens[$0.cell] == nil && validValues($0.oldValue) && validNotes($0.oldNotes) }
        && s.hintsUsed >= 0 && s.checksUsed >= 0 && s.elapsed.isFinite && s.elapsed >= 0
}

@JS func sudokuCommand(_ saved: String, _ command: String, _ timestamp: Double) -> String {
    guard timestamp.isFinite, timestamp >= 0, timestamp < 4102444800 else { return "{}" }
    let now = Date(timeIntervalSince1970: timestamp)
    var state: WebSave
    if saved.isEmpty { state = WebSave(bank: TokenBank(since: now)) }
    else {
        // A malformed private pending edit index must never reach GameSession.
        let raw = (try? JSONSerialization.jsonObject(with: Data(saved.utf8))) as? [String: Any]
        guard let decoded = try? JSONDecoder().decode(WebSave.self, from: Data(saved.utf8)),
              [1, 2].contains(decoded.schema), decoded.bank.plan == .standard, decoded.bank.leagueBonus == 0,
              (0...TokenBank.capacity).contains(decoded.bank.stored), decoded.bank.purchased == 0, decoded.bank.earned == 0,
              decoded.bank.since.timeIntervalSince1970.isFinite, decoded.solved >= 0,
              decoded.daily.map({ $0.isValid }) ?? true,
              (decoded.suspended?.count ?? 0) <= 100,
              decoded.session.map(validSoloSession) ?? true else { return "{}" }
        if let pending = (raw?["session"] as? [String: Any])?["pendingCells"] as? [Int], !pending.allSatisfy({ (0..<(decoded.session?.puzzle.cellCount ?? 0)).contains($0) }) { return "{}" }
        if let s = raw?["session"] as? [String: Any] {
            for key in ["nextGroup", "lastEntryGroup", "penalisedGroup", "mistakesCount", "checksCount", "openedCount", "manualUndoCount", "takeBackCount", "scoringMoveCount"] {
                if let value = s[key] as? Int, !(0...1_000_000).contains(value) { return "{}" }
            }
        }
        state = decoded
        state.schema = 2 // Older clients must reject rather than overwrite new progression.
    }
    guard let c = try? JSONDecoder().decode(WebCommand.self, from: Data(command.utf8)) else {
        return reply(state, now: now, error: "Invalid command")
    }
    state.bank = state.bank.settled(at: now)
    if let region = c.region, region.utf8.count == 2 { state.regionCode = region }
    let utcDay = Int(timestamp / 86_400)
    let today = DayKey(dayNumber: c.today.flatMap { abs(Double($0) - Double(utcDay)) <= 1 ? $0 : nil } ?? utcDay)
    state.today = today
    if state.session?.completed != false, let day = state.selectedDay,
       !AccessPolicy(entitlements: .none).access(toDaily: day, today: today).isPlayable { state.selectedDay = today }
    if state.daily == nil, let seed = c.playerSeed.flatMap({ UInt64($0) }), seed != 0 {
        state.daily = WebDailyProgress(player: seed)
    }
    if c.type == "leave" {
        if let s = state.session, !s.completed {
            var suspended = state.suspended ?? [:]
            guard suspended.count < 100 || suspended[resumeKey(s)] != nil else {
                return reply(state, now: now, error: "Finish a saved puzzle first")
            }
            var parked = s
            if let elapsed = c.elapsed, elapsed.isFinite, state.started { parked.elapsed = max(s.elapsed, min(max(elapsed, 0), 31_536_000)) }
            suspended[resumeKey(s)] = WebSuspended(session: parked, started: state.started,
                hintEntries: state.hintEntries, hintDepth: state.hintDepth)
            state.suspended = suspended
        }
        state.session = nil; state.started = false; state.hintEntries = nil; state.hintDepth = nil
        return reply(state, now: now)
    }
    if c.type == "resume" {
        guard state.session?.completed != false, let key = c.resumeID,
              let saved = state.suspended?[key], resumeKey(saved.session) == key,
              validSoloSession(saved.session) else { return reply(state, now: now, error: "Saved puzzle unavailable") }
        state.session = saved.session; state.started = saved.started
        state.hintEntries = saved.hintEntries; state.hintDepth = saved.hintDepth
        state.suspended?.removeValue(forKey: key)
        state.mode = saved.session.dailyDay == nil ? "explore" : "today"
        state.selectedDay = saved.session.dailyDay ?? today
        return reply(state, now: now)
    }
    if c.type == "viewMode" {
        guard state.session?.completed != false, let mode = c.mode, ["explore", "today"].contains(mode)
        else { return reply(state, now: now, error: "Return to the puzzle list first") }
        state.session = nil; state.started = false
        state.mode = mode
        state.selectedDay = today
        return reply(state, now: now)
    }
    if c.type == "viewDay" {
        guard state.session?.completed != false, let n = c.day,
              abs(Double(n) - Double(today.dayNumber)) <= 3660
        else { return reply(state, now: now, error: "Date unavailable") }
        let day = DayKey(dayNumber: n)
        guard AccessPolicy(entitlements: .none).access(toDaily: day, today: today).isPlayable
        else { return reply(state, now: now, error: "Date unavailable") }
        state.session = nil; state.started = false
        state.selectedDay = day
        return reply(state, now: now)
    }
    if c.type == "view" {
        if let kind = c.kind.flatMap(PuzzleKind.init(rawValue:)), state.session?.completed != false {
            if state.session?.puzzle.kind != kind { state.session = nil; state.started = false }
            state.selectedKind = kind
        }
        return reply(state, now: now)
    }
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
    if c.type == "startDaily" {
        guard state.session?.completed != false,
              var progress = state.daily, let kind = c.kind.flatMap(PuzzleKind.init(rawValue:)),
              let difficulty = c.difficulty.flatMap(Difficulty.init(rawValue:)) else { return reply(state, now: now, error: "Daily unavailable") }
        let day = state.selectedDay ?? today
        let policy = AccessPolicy(entitlements: .none)
        guard policy.access(toDaily: day, today: today).isPlayable, progress.open(day).contains(difficulty),
              progress.kinds(day, difficulty).contains(kind) else { return reply(state, now: now, error: "Clear the previous difficulty first") }
        let key = "daily|\(day.description)|\(kind.rawValue)|\(difficulty.rawValue)"
        if state.suspended?[key] != nil { return reply(state, now: now, error: "Resume the saved puzzle") }
        let puzzle = DailyChallenge.puzzle(for: kind, day: day, tier: difficulty)
        guard PuzzleValidator.validate(puzzle).isValid else { return reply(state, now: now, error: "Invalid generated puzzle") }
        let cost = policy.attemptCost(difficulty, retry: state.attempted.contains(key))
        if [.hard, .expert].contains(difficulty), progress.freeAttempts(today) > 0 {
            progress.freeAttemptsUsed[today, default: 0] += 1
        } else {
            guard let bank = state.bank.spending(cost, at: now) else { return reply(state, now: now, error: "Not enough Core Photons") }
            state.bank = bank
        }
        verifiedPuzzle = puzzle
        state.attempted.insert(key); state.daily = progress
        state.session = GameSession(puzzle: puzzle, dailyDay: day)
        state.mode = "today"; state.selectedKind = kind; state.started = false
        state.hintEntries = nil; state.hintDepth = nil
        return reply(state, now: now)
    }
    if c.type == "start" {
        let kind = c.kind.flatMap(PuzzleKind.init(rawValue:)) ?? .sudoku
        guard let seedString = c.seed, let seed = UInt64(seedString),
              let difficultyString = c.difficulty, let difficulty = Difficulty(rawValue: difficultyString),
              unlocked(state, kind, difficulty) else { return reply(state, now: now, error: "Clear the previous difficulty first") }
        if let active = state.session, !active.completed { return reply(state, now: now, error: "Finish the current puzzle first") }
        let puzzle = PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: seed)
        guard PuzzleValidator.validate(puzzle).isValid else { return reply(state, now: now, error: "Invalid generated puzzle") }
        verifiedPuzzle = puzzle
        let cost = AccessPolicy(entitlements: .none).attemptCost(difficulty, retry: state.attempted.contains(puzzle.id))
        guard state.suspended?["explore|\(puzzle.id)"] == nil else { return reply(state, now: now, error: "Resume the saved puzzle") }
        if [.hard, .expert].contains(difficulty), var daily = state.daily, daily.freeAttempts(today) > 0 {
            daily.freeAttemptsUsed[today, default: 0] += 1
            state.daily = daily
        } else {
            guard let next = state.bank.spending(cost, at: now) else { return reply(state, now: now, error: "Not enough Core Photons") }
            state.bank = next
        }
        state.mode = "explore"
        state.attempted.insert(puzzle.id)
        state.selectedKind = kind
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
        guard !session.puzzle.kind.isMoveBased, let cell = c.cell, session.entries.indices.contains(cell),
              c.value.map({ session.puzzle.symbols.contains($0) }) ?? true else { return reply(state, now: now, error: "Invalid cell") }
        let changed: Bool
        if c.type == "set" && session.puzzle.kind == .mapColouring { changed = session.setRegion(of: cell, to: c.value) }
        else if c.type == "set" { changed = session.set(cell, to: c.value) }
        else if session.puzzle.kind.usesNumberPad, let value = c.value { changed = session.toggleNote(value, at: cell) }
        else { changed = false }
        if changed { state.started = true }
    case "paint":
        guard [.nonogram, .maze, .shapeFit].contains(session.puzzle.kind), let cells = c.cells,
              !cells.isEmpty, cells.count <= session.puzzle.cellCount else {
            return reply(state, now: now, error: "Invalid stroke")
        }
        if !state.started, let t = c.gestureElapsed, t.isFinite {
            session.elapsed = max(0, min(t, 31_536_000))
        }
        do { session = try CanonicalBoardAction.paint(cells: cells, value: c.value).replay(on: session) }
        catch { return reply(state, now: now, error: "Invalid stroke") }
        state.started = true
    case "move":
        guard let from = c.cell, let to = c.to, session.legalMoves.contains(PuzzleMove(from: from, to: to)) else { return reply(state, now: now, error: "Invalid move") }
        if session.make(PuzzleMove(from: from, to: to)) { state.started = true }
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
        if let day = session.dailyDay, let daily = state.daily {
            if daily.clears(day, session.puzzle.difficulty).contains(session.puzzle.kind) {
                state.session = session
                return reply(state, now: now)
            }
            state.daily?.finish(session, today: today)
        }
        state.solved += 1
        let difficulty = session.puzzle.difficulty
        let kind = session.puzzle.kind
        let key = difficulty.rawValue
        if kind == .sudoku {
            state.cleared.insert(difficulty)
            if session.hintsUsed == 0 && session.checksUsed == 0,
               state.best[key].map({ session.effectiveElapsed < $0 }) ?? true { state.best[key] = session.effectiveElapsed }
        } else {
            var clears = state.clearedByKind ?? [:]
            clears[kind.rawValue, default: []].insert(difficulty)
            state.clearedByKind = clears
            var best = state.bestByKind ?? [:]
            let record = "\(kind.rawValue)-\(key)"
            if session.hintsUsed == 0 && session.checksUsed == 0,
               best[record].map({ session.effectiveElapsed < $0 }) ?? true { best[record] = session.effectiveElapsed }
            state.bestByKind = best
        }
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
