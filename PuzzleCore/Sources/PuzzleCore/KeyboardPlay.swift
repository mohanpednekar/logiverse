// The rules of playing a grid from a hardware keyboard (a Mac, or an iPad with one).

public enum KeyboardMove: CaseIterable, Sendable {
    case up, down, left, right

    /// The cell next to `cell` on a square grid `size` wide. Stops at the edges; with no cell
    /// chosen yet, any arrow chooses the first.
    public func from(_ cell: Int?, size: Int) -> Int {
        guard let cell, (0..<size * size).contains(cell) else { return 0 }
        var row = cell / size, column = cell % size
        switch self {
        case .up: row = max(0, row - 1)
        case .down: row = min(size - 1, row + 1)
        case .left: column = max(0, column - 1)
        case .right: column = min(size - 1, column + 1)
        }
        return row * size + column
    }
}

/// Builds numbers from typed digits, for grids whose numbers go past nine.
public struct DigitEntry: Sendable {
    public let highest: Int
    /// Digits typed that could still be the start of a longer number.
    public private(set) var pending: Int?

    public init(highest: Int) { self.highest = highest }

    /// The numbers to enter after typing `digit`, in order: often one, none while the entry
    /// could still grow, two when the digit can't join the ones before it.
    public mutating func type(_ digit: Int) -> [Int] {
        var entered: [Int] = []
        if let held = pending, held * 10 + digit > highest { entered.append(held); pending = nil }
        let value = (pending ?? 0) * 10 + digit
        pending = nil
        guard value > 0, value <= highest else { return entered }
        if value * 10 > highest { entered.append(value) } else { pending = value }
        return entered
    }

    /// Ends the entry: the number still waiting, if any.
    public mutating func finish() -> Int? {
        defer { pending = nil }
        return pending
    }
}
