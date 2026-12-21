import Foundation
import Observation
import PuzzleCore

enum GameRoute: Hashable {
    /// The nonce makes every "new puzzle" route distinct, so "Next puzzle" always pushes a fresh game.
    case new(PuzzleKind, Difficulty, nonce: UUID = UUID())
    case daily(PuzzleKind, DayKey)
    case resume(String)

    var kind: PuzzleKind? {
        switch self {
        case .new(let k, _, _), .daily(let k, _): k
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
    var isPaused = false
    private(set) var isNewBest = false
    private(set) var showCompletion = false

    // Haptic triggers (the view maps these to sensory feedback).
    private(set) var tapTick = 0
    private(set) var errorTick = 0
    private(set) var successTick = 0

    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var paintValue: Int??

    init(route: GameRoute, store: ProgressStore) {
        self.route = route
        self.store = store
    }

    var daily: DayKey? {
        if let day = session?.dailyDay { return day }
        if case .daily(_, let day) = route { return day }
        return nil
    }

    var puzzle: Puzzle? { session?.puzzle }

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
        }
    }

    private func begin(_ s: GameSession, isNew: Bool) {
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
        case .sudoku, .futoshiki:
            selected = cell
            tapTick += 1
        case .takuzu:
            selected = cell
            // Empty → sun → moon → empty.
            apply(&s, cell: cell) { $0.cycle(cell, order: [nil, 1, 0]) }
        case .nonogram:
            selected = cell
            let target = paintMode == .fill ? 1 : 0
            let value: Int? = s.entries[cell] == target ? nil : target
            apply(&s, cell: cell) { $0.set(cell, to: value) }
        }
    }

    /// Nonogram drag-painting: the first cell decides whether the stroke paints or erases.
    func paint(_ cell: Int, isFirst: Bool) {
        guard var s = session, !s.completed, !isPaused, s.puzzle.kind == .nonogram else { return }
        let target = paintMode == .fill ? 1 : 0
        if isFirst {
            s.beginBatch()
            paintValue = s.entries[cell] == target ? .some(nil) : .some(target)
        }
        guard let value = paintValue else { return }
        selected = cell
        if s.entries[cell] != value {
            apply(&s, cell: cell) { $0.set(cell, to: value) }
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
            if s.toggleNote(value, at: cell) { session = s; tapTick += 1 }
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
            tapTick += 1
        }
    }

    func hint() {
        guard var s = session, !isPaused else { return }
        if let cell = s.hint(preferring: selected) {
            selected = cell
            commit(s)
            tapTick += 1
        }
    }

    @discardableResult
    func clearMistakes() -> Int {
        guard var s = session else { return 0 }
        let removed = s.clearMistakes()
        commit(s)
        if removed > 0 { errorTick += 1 }
        return removed
    }

    func restart() {
        guard let p = session?.puzzle else { return }
        store.clearSession(id: p.id)
        selected = nil
        begin(GameSession(puzzle: p, dailyDay: daily), isNew: false)
    }

    private func apply(_ s: inout GameSession, cell: Int, _ change: (inout GameSession) -> Bool) {
        guard change(&s) else { return }
        commit(s)
        if s.completed { return }
        if store.settings.highlightConflicts, conflicts.contains(cell) { errorTick += 1 } else { tapTick += 1 }
    }

    private func commit(_ s: GameSession) {
        session = s
        conflicts = s.conflicts
        if s.completed && !showCompletion {
            timerTask?.cancel()
            isNewBest = store.recordSolve(s)
            store.flush()
            successTick += 1
            showCompletion = true
        }
    }

    func dismissCompletion() { showCompletion = false }
}
