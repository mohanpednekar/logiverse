import PuzzleCore
import SwiftUI

/// Play from a hardware keyboard, on a Mac or an iPad. Number grids take arrows and typing;
/// every puzzle takes ⌘Z and Space. It calls the same `GameModel` actions as the screen's own
/// controls, so rules, clocks and haptics are theirs.
struct KeyboardControls: View {
    let model: GameModel
    @State private var digits = DigitEntry(highest: 9)
    @State private var held: Held?
    @State private var waiting: Task<Void, Never>?

    /// Where the digit still waiting was typed: it is entered there or not at all.
    private struct Held: Equatable {
        let cell: Int?
        let entries: [Int?]?
        let notes: Bool
    }

    private var here: Held { Held(cell: model.selected, entries: model.session?.entries, notes: model.noteMode) }

    /// As the screen's controls: nothing plays while the board is locked or solved.
    private var canPlay: Bool { !model.isLocked && model.session?.completed == false }

    var body: some View {
        // Invisible buttons: a shortcut works wherever the focus is.
        ZStack {
            key("z", .command) {
                finishTyping()
                if canPlay, model.session?.canUndo == true { model.undo() }
            }
            key(.space) {
                // As the on-screen clock: only a clock that has started can be held or resumed.
                finishTyping()
                guard model.isPaused || model.clockRunning, !model.leagueAwaitingStart,
                      model.session?.completed == false else { return }
                model.togglePause()
            }
            if let puzzle = model.puzzle, puzzle.kind.usesNumberPad {
                key(.upArrow) { move(.up, size: puzzle.size) }
                key(.downArrow) { move(.down, size: puzzle.size) }
                key(.leftArrow) { move(.left, size: puzzle.size) }
                key(.rightArrow) { move(.right, size: puzzle.size) }
                ForEach(0..<10, id: \.self) { digit in
                    key(KeyEquivalent(Character("\(digit)"))) { type(digit, highest: puzzle.symbols.max() ?? 9) }
                }
                key(.delete) { finishTyping(); if canPlay { model.erase() } }
                key("n") { finishTyping(); if canPlay { model.toggleNoteMode() } }
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .onDisappear { waiting?.cancel() }
    }

    private func key(_ key: KeyEquivalent, _ modifiers: EventModifiers = [], action: @escaping () -> Void) -> some View {
        // A sheet, ad or alert over the game takes the keyboard too: a key must not reach under it.
        Button("") { if !Self.isCovered { action() } }.keyboardShortcut(key, modifiers: modifiers)
    }

    private static var isCovered: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.isKeyWindow && $0.rootViewController?.presentedViewController != nil }
    }

    private func move(_ direction: KeyboardMove, size: Int) {
        finishTyping()
        guard canPlay else { return }
        // In a number grid a tap only chooses the cell.
        model.tap(direction.from(model.selected, size: size))
    }

    private func type(_ digit: Int, highest: Int) {
        waiting?.cancel()
        if digits.highest != highest || (digits.pending != nil && held != here) { digits = DigitEntry(highest: highest) }
        guard canPlay else { return }
        for value in digits.type(digit) { model.enter(value) }
        held = here
        guard digits.pending != nil else { return }
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { finishTyping() }
        }
    }

    private func finishTyping() {
        waiting?.cancel()
        let unmoved = held == here
        if let value = digits.finish(), unmoved, canPlay { model.enter(value) }
    }
}
