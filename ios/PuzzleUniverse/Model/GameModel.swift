import Foundation
import Observation
import PuzzleCore

enum GameRoute: Hashable {
    /// The nonce makes every "new puzzle" route distinct, so "Next puzzle" always pushes a fresh game.
    case new(PuzzleKind, Difficulty, nonce: UUID = UUID())
    case daily(PuzzleKind, DayKey)
    case resume(String)
    case pack(PackLevelRef)

    var kind: PuzzleKind? {
        switch self {
        case .new(let k, _, _), .daily(let k, _): k
        case .pack(let ref): PackCatalog.bundled.level(ref)?.kind
        case .resume: nil
        }
    }
}

enum PaintMode: String, CaseIterable {
    case fill
    case cross
}

@MainActor
@Observable
final class GameModel {
    let route: GameRoute
    private let store: ProgressStore

    private(set) var session: GameSession?
    private(set) var conflicts: Set<Int> = []
    var selected: Int?
    var noteMode = false
    var paintMode: PaintMode = .fill
    /// Shape fit: the piece the player is placing (pieces are numbered from 1).
    private(set) var brush = 1
    var isPaused = false
    private(set) var isNewBest = false
    private(set) var showCompletion = false
    /// True when this solve finished the last unsolved level of a pack.
    private(set) var finishedPack = false

    @ObservationIgnored private let haptics: Haptics
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var paintValue: Int??

    init(route: GameRoute, store: ProgressStore, haptics: Haptics? = nil) {
        self.route = route
        self.store = store
        self.haptics = haptics ?? .shared
    }

    var daily: DayKey? {
        if let day = session?.dailyDay { return day }
        if case .daily(_, let day) = route { return day }
        return nil
    }

    var packLevel: PackLevelRef? {
        if let level = session?.packLevel { return level }
        if case .pack(let ref) = route { return ref }
        return nil
    }

    var pack: PuzzlePack? { packLevel.flatMap { PackCatalog.bundled.pack(id: $0.packID) } }

    var puzzle: Puzzle? { session?.puzzle }

    /// Where "Next" goes from the completion screen: the next level of a pack, another
    /// puzzle of the same kind, or nowhere for a daily (there is only one per day).
    var nextRoute: GameRoute? {
        guard let s = session, daily == nil else { return nil }
        if let level = packLevel {
            guard let next = pack?.level(level.index + 1) else { return nil }
            return .pack(next.ref)
        }
        return .new(s.puzzle.kind, s.puzzle.difficulty)
    }

    // MARK: Lifecycle

    func load() async {
        guard session == nil else { return }
        switch route {
        case .resume(let id):
            if let saved = store.savedSession(id: id) { begin(saved, isNew: false) }
        case .new(let kind, let difficulty, _):
            let puzzle = await Task.detached(priority: .userInitiated) {
                PuzzleGenerator.random(kind: kind, difficulty: difficulty)
            }.value
            begin(GameSession(puzzle: puzzle), isNew: true)
        case .daily(let kind, let day):
            let puzzle = await Task.detached(priority: .userInitiated) {
                DailyChallenge.puzzle(for: kind, day: day)
            }.value
            if var saved = store.savedSession(id: puzzle.id) {
                saved.identifyDaily(day)
                begin(saved, isNew: false)
            } else {
                begin(GameSession(puzzle: puzzle, dailyDay: day), isNew: true)
            }
        case .pack(let ref):
            guard let level = PackCatalog.bundled.level(ref) else { return }
            let puzzle = await Task.detached(priority: .userInitiated) { level.puzzle() }.value
            if let saved = store.savedSession(id: puzzle.id), saved.packLevel == ref {
                begin(saved, isNew: false)
            } else {
                begin(GameSession(puzzle: puzzle, packLevel: ref), isNew: true)
            }
        }
    }

    private func begin(_ s: GameSession, isNew: Bool) {
        haptics.prepare()
        session = s
        conflicts = s.conflicts
        if isNew, s.dailyDay.map({ !store.dailyCompleted($0).contains(s.puzzle.kind) }) ?? true {
            store.recordStart(s.puzzle.kind)
        }
        startTimer()
    }

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, var s = self.session, !s.completed else { return }
                if !self.isPaused {
                    s.elapsed += 1
                    self.session = s
                    ticks += 1
                    if ticks % 5 == 0 { self.store.save(s) }
                }
            }
        }
    }

    func suspend() {
        if let s = session, !s.completed { store.save(s) }
        store.flush()
    }

    func stop() {
        timerTask?.cancel()
        suspend()
    }

    // MARK: Input

    func tap(_ cell: Int) {
        guard var s = session, !s.completed, !isPaused else { return }
        switch s.puzzle.kind {
        case .sudoku, .futoshiki, .latinSquare, .magicSquare:
            selected = cell
            haptics.play(.select)
        case .takuzu:
            selected = cell
            // Empty → sun → moon → empty.
            apply(&s, cell: cell) { $0.cycle(cell, order: [nil, 1, 0]) }
        case .nonogram:
            selected = cell
            let target = paintMode == .fill ? 1 : 0
            let value: Int? = s.entries[cell] == target ? nil : target
            apply(&s, cell: cell) { $0.set(cell, to: value) }
        case .maze:
            selected = cell
            let value: Int? = s.entries[cell] == 1 ? nil : 1
            apply(&s, cell: cell) { $0.set(cell, to: value) }
        case .shapeFit:
            selected = cell
            let value: Int? = s.entries[cell] == brush ? nil : brush
            apply(&s, cell: cell) { $0.set(cell, to: value) }
        case .pegSolitaire:
            tapPeg(cell, in: &s)
        case .sowing:
            selected = nil
            makeMove(&s, PuzzleMove(from: cell, to: cell))
        }
    }

    /// Peg solitaire: tapping a peg picks it up; tapping an empty hole jumps the chosen peg
    /// there, or the only peg that can reach it.
    private func tapPeg(_ cell: Int, in s: inout GameSession) {
        if s.entries[cell] == 1 {
            selected = cell
            haptics.play(.select)
            return
        }
        guard !s.isGiven(cell) else { return }
        let into = s.legalMoves.filter { $0.to == cell }
        guard let move = into.first(where: { $0.from == selected }) ?? (into.count == 1 ? into[0] : nil) else { return }
        makeMove(&s, move)
    }

    /// Makes a jump or a sowing, then plays one haptic: the move itself, or a warning when it
    /// leaves no move to make.
    private func makeMove(_ s: inout GameSession, _ move: PuzzleMove) {
        guard s.make(move) else { return }
        selected = s.puzzle.kind == .pegSolitaire ? move.to : nil
        commit(s)
        if s.completed { return } // The celebration already played.
        haptics.play(strongestOf: s.isStuck ? [.move, .stuck] : [.move])
    }

    /// Shape fit: choose the piece to place.
    func choosePiece(_ piece: Int) {
        guard piece != brush else { return }
        brush = piece
        haptics.play(.toggle)
    }

    /// The value a drag stroke paints: nonograms follow the paint mode, mazes mark the path.
    private var strokeTarget: Int {
        switch session?.puzzle.kind {
        case .maze: return 1
        case .shapeFit: return brush
        default: return paintMode == .fill ? 1 : 0
        }
    }

    /// Nonogram, maze and shape-fit drag-painting: the first cell decides whether the stroke paints or erases.
    func paint(_ cell: Int, isFirst: Bool) {
        guard var s = session, !s.completed, !isPaused, [.nonogram, .maze, .shapeFit].contains(s.puzzle.kind) else { return }
        let target = strokeTarget
        if isFirst {
            s.beginBatch()
            paintValue = s.entries[cell] == target ? .some(nil) : .some(target)
        }
        guard let value = paintValue else { return }
        selected = cell
        if s.entries[cell] != value {
            apply(&s, cell: cell, as: .paint) { $0.set(cell, to: value) }
        } else {
            session = s
        }
    }

    func endPaint() {
        guard var s = session else { return }
        s.endBatch()
        session = s
        paintValue = nil
    }

    func enter(_ value: Int) {
        guard var s = session, let cell = selected, !s.completed, !isPaused, !s.isGiven(cell) else { return }
        if noteMode {
            if s.toggleNote(value, at: cell) { session = s; haptics.play(.mark) }
            return
        }
        let newValue: Int? = s.entries[cell] == value ? nil : value
        apply(&s, cell: cell) { $0.set(cell, to: newValue) }
    }

    func erase() {
        guard var s = session, let cell = selected, !isPaused else { return }
        apply(&s, cell: cell) { $0.set(cell, to: nil) }
    }

    func undo() {
        guard var s = session, !isPaused else { return }
        if let cell = s.undo() {
            selected = cell
            commit(s)
            haptics.play(.undo)
        }
    }

    func hint() {
        guard var s = session, !isPaused else { return }
        if let cell = s.hint(preferring: selected) {
            selected = cell
            commit(s)
            if !s.completed { haptics.play(.hint) }
        }
    }

    @discardableResult
    func clearMistakes() -> Int {
        guard var s = session else { return 0 }
        let removed = s.clearMistakes()
        commit(s)
        haptics.play(removed > 0 ? .mistakesRemoved : .checkClean)
        return removed
    }

    func togglePause() {
        isPaused.toggle()
        haptics.play(.toggle)
    }

    func toggleNoteMode() {
        noteMode.toggle()
        haptics.play(.toggle)
    }

    func setPaintMode(_ mode: PaintMode) {
        guard mode != paintMode else { return }
        paintMode = mode
        haptics.play(.toggle)
    }

    func restart() {
        guard let p = session?.puzzle else { return }
        haptics.play(.destructive)
        store.clearSession(id: p.id)
        selected = nil
        begin(GameSession(puzzle: p, dailyDay: daily, packLevel: packLevel), isNew: false)
    }

    /// Applies a change to one cell, then plays the single haptic that best describes it.
    /// `touch` overrides the plain input event (a drag stroke paints rather than places).
    private func apply(_ s: inout GameSession, cell: Int, as touch: HapticEvent? = nil,
                       _ change: (inout GameSession) -> Bool) {
        let before = s
        guard change(&s) else { return }
        commit(s)
        if s.completed { return } // The celebration already played.
        haptics.play(strongestOf: moveHaptics(from: before, to: s, cell: cell, touch: touch))
    }

    /// The haptic candidates for one move: what the finger did, plus what it meant for the rules.
    private func moveHaptics(from before: GameSession, to after: GameSession, cell: Int,
                             touch: HapticEvent?) -> [HapticEvent] {
        let value = after.entries[cell]
        var events: [HapticEvent]
        if let touch {
            events = [touch]
        } else if value == nil {
            events = [.clear]
        } else if after.puzzle.kind == .nonogram && value == 0 {
            events = [.mark] // A cross is an annotation, not a fill.
        } else {
            events = [.place]
        }
        // Rule feedback follows the player's choice to see conflicts at all.
        guard store.settings.highlightConflicts else { return events }
        if value != nil, conflicts.contains(cell) {
            events.append(.conflict)
        } else if !after.completedGroups.subtracting(before.completedGroups).isEmpty {
            events.append(.lineComplete)
        }
        return events
    }

    private func commit(_ s: GameSession) {
        session = s
        conflicts = s.conflicts
        if s.completed && !showCompletion {
            timerTask?.cancel()
            let streakBefore = s.dailyDay.map { store.dailyStreak(today: $0) } ?? 0
            let packWasComplete = pack.map { store.isComplete($0) } ?? true
            isNewBest = store.recordSolve(s)
            let streakAfter = s.dailyDay.map { store.dailyStreak(today: $0) } ?? 0
            finishedPack = !packWasComplete && pack.map { store.isComplete($0) } == true
            store.flush()
            // Finishing a whole pack is the rarest moment, so it leads.
            let celebrations: [HapticEvent?] = [
                finishedPack ? .unlock : nil,
                isNewBest ? .personalBest : nil,
                streakAfter > streakBefore && streakAfter >= 2 ? .streakExtended : nil,
                .solved,
            ]
            haptics.play(strongestOf: celebrations.compactMap { $0 })
            showCompletion = true
        }
    }

    func dismissCompletion() { showCompletion = false }
}
