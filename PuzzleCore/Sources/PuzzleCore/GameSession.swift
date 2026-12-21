import Foundation

/// The player's progress on one puzzle: entries, pencil notes, undo history and stats.
/// Pure value type so it can be saved, restored and unit-tested without UI.
public struct GameSession: Codable, Hashable, Sendable {
    public struct Move: Codable, Hashable, Sendable {
        public let cell: Int
        public let oldValue: Int?
        public let oldNotes: Set<Int>
        /// Moves sharing a group are undone together (e.g. one drag stroke).
        public let group: Int
    }

    public let puzzle: Puzzle
    /// Stored with the session so Continue retains the original daily identity.
    /// Optional for compatibility with saves from the first app version.
    public private(set) var dailyDay: DayKey?
    /// The pack level this game belongs to, if it was opened from a puzzle pack.
    /// Optional for compatibility with saves from before packs existed.
    public private(set) var packLevel: PackLevelRef?
    public private(set) var entries: [Int?]
    public private(set) var notes: [Set<Int>]
    public private(set) var history: [Move] = []
    public private(set) var hintsUsed = 0
    public var elapsed: TimeInterval = 0
    public private(set) var completed = false
    private var nextGroup = 0
    private var batching = false

    public init(puzzle: Puzzle, dailyDay: DayKey? = nil, packLevel: PackLevelRef? = nil) {
        self.puzzle = puzzle
        self.dailyDay = dailyDay
        self.packLevel = packLevel
        entries = puzzle.givens
        notes = Array(repeating: [], count: puzzle.cellCount)
    }

    /// Reassociate an old saved daily puzzle when opened through its dated daily card.
    public mutating func identifyDaily(_ day: DayKey) {
        dailyDay = dailyDay ?? day
    }

    public func isGiven(_ cell: Int) -> Bool { puzzle.givens[cell] != nil }

    public var conflicts: Set<Int> { Rules.conflicts(in: puzzle, entries: entries) }

    /// Rule groups (see `Rules.groups(of:)`) that are currently complete and valid.
    public var completedGroups: Set<Int> { Rules.completedGroups(in: puzzle, entries: entries) }

    public var canUndo: Bool { !history.isEmpty && !completed }

    /// Fraction of player-fillable cells that currently hold the right value.
    public var progress: Double {
        let open = (0..<puzzle.cellCount).filter { !isGiven($0) }
        guard !open.isEmpty else { return 1 }
        let right = open.filter { cellIsCorrect($0) }.count
        return Double(right) / Double(open.count)
    }

    private func cellIsCorrect(_ cell: Int) -> Bool {
        if puzzle.kind == .nonogram || puzzle.kind == .maze {
            // Crossed (nonogram), blank and off-path all mean "empty".
            return (entries[cell] == 1) == (puzzle.solution[cell] == 1)
        }
        return entries[cell] == puzzle.solution[cell]
    }

    // MARK: Editing

    /// Starts grouping subsequent edits into a single undo step.
    public mutating func beginBatch() {
        nextGroup += 1
        batching = true
    }

    public mutating func endBatch() {
        batching = false
    }

    private mutating func record(_ cell: Int, sameGroup: Bool = false) {
        if !batching && !sameGroup { nextGroup += 1 }
        history.append(Move(cell: cell, oldValue: entries[cell], oldNotes: notes[cell], group: nextGroup))
    }

    /// Sets (or clears, with nil) a cell. Returns true if anything changed.
    @discardableResult
    public mutating func set(_ cell: Int, to value: Int?) -> Bool {
        guard !completed, !isGiven(cell), entries[cell] != value else { return false }
        record(cell)
        entries[cell] = value
        if value != nil { notes[cell] = [] }
        if let v = value, puzzle.kind.usesNumberPad {
            clearNotes(v, peersOf: cell)
        }
        checkCompletion()
        return true
    }

    /// Takuzu/Nonogram tap behaviour: cycle through empty → first symbol → second symbol → empty.
    @discardableResult
    public mutating func cycle(_ cell: Int, order: [Int?]) -> Bool {
        let current = entries[cell]
        let index = order.firstIndex(where: { $0 == current }) ?? -1
        return set(cell, to: order[(index + 1) % order.count])
    }

    @discardableResult
    public mutating func toggleNote(_ value: Int, at cell: Int) -> Bool {
        guard !completed, !isGiven(cell), entries[cell] == nil else { return false }
        record(cell)
        if notes[cell].contains(value) { notes[cell].remove(value) } else { notes[cell].insert(value) }
        return true
    }

    @discardableResult
    public mutating func undo() -> Int? {
        guard canUndo, let group = history.last?.group else { return nil }
        var cell: Int?
        while let move = history.last, move.group == group {
            history.removeLast()
            entries[move.cell] = move.oldValue
            notes[move.cell] = move.oldNotes
            cell = move.cell
        }
        return cell
    }

    /// Reveals one cell: prefers the selected cell if it's wrong or empty, else the
    /// first wrong cell, else the first empty one. Returns the revealed cell.
    @discardableResult
    public mutating func hint(preferring selected: Int? = nil) -> Int? {
        guard !completed else { return nil }
        let candidates = (0..<puzzle.cellCount).filter { !isGiven($0) && !cellIsCorrect($0) }
        let wrong = candidates.filter { entries[$0] != nil }
        let target: Int?
        if let selected, candidates.contains(selected) { target = selected } else { target = wrong.first ?? candidates.first }
        guard let cell = target else { return nil }
        hintsUsed += 1
        // A maze cell off the path is shown by taking the mark away.
        set(cell, to: puzzle.kind == .maze && puzzle.solution[cell] == 0 ? nil : puzzle.solution[cell])
        return cell
    }

    /// Removes every wrong entry (a gentle "check" for stuck players).
    public mutating func clearMistakes() -> Int {
        var removed = 0
        for cell in 0..<puzzle.cellCount where !isGiven(cell) && entries[cell] != nil && !cellIsCorrect(cell) {
            if puzzle.kind == .nonogram && entries[cell] == 0 && puzzle.solution[cell] == 0 { continue }
            set(cell, to: nil)
            removed += 1
        }
        return removed
    }

    private mutating func clearNotes(_ value: Int, peersOf cell: Int) {
        let n = puzzle.size
        if puzzle.kind == .magicSquare {
            // Every number appears once in the whole square.
            for other in 0..<puzzle.cellCount { clearPeerNote(value, at: other) }
            return
        }
        let r = cell / n, c = cell % n
        for k in 0..<n {
            clearPeerNote(value, at: r * n + k)
            clearPeerNote(value, at: k * n + c)
        }
        if puzzle.kind == .sudoku {
            let r0 = (r / 3) * 3, c0 = (c / 3) * 3
            for dr in 0..<3 { for dc in 0..<3 { clearPeerNote(value, at: (r0 + dr) * n + c0 + dc) } }
        }
    }

    private mutating func clearPeerNote(_ value: Int, at cell: Int) {
        guard notes[cell].contains(value) else { return }
        // The automatic note cleanup belongs to the same move as the entry.
        record(cell, sameGroup: true)
        notes[cell].remove(value)
    }

    private mutating func checkCompletion() {
        completed = (0..<puzzle.cellCount).allSatisfy { isGiven($0) || cellIsCorrect($0) }
    }
}
