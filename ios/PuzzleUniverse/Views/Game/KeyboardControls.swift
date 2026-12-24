import PuzzleCore
import SwiftUI

/// Play from a hardware keyboard, on a Mac or an iPad. Number grids and Nonogram take arrows and
/// typing; every puzzle takes ⌘Z and Space. It calls the same `GameModel` actions as the screen's
/// own controls, so rules, clocks and haptics are theirs.
struct KeyboardControls: View {
    let model: GameModel
    @State private var digits = DigitEntry(highest: 9)
    @State private var waiting: Task<Void, Never>?

    var body: some View {
        // Invisible buttons: a shortcut works wherever the focus is.
        ZStack {
            key("z", .command) { finishTyping(); model.undo() }
            key(.space) {
                // As the on-screen clock: only a clock that has started can be held or resumed.
                finishTyping()
                guard model.isPaused || model.clockRunning, !model.leagueAwaitingStart,
                      model.session?.completed == false else { return }
                model.togglePause()
            }
            if let puzzle = model.puzzle {
                if puzzle.kind.usesNumberPad || puzzle.kind == .nonogram {
                    key(.upArrow) { move(.up, size: puzzle.size) }
                    key(.downArrow) { move(.down, size: puzzle.size) }
                    key(.leftArrow) { move(.left, size: puzzle.size) }
                    key(.rightArrow) { move(.right, size: puzzle.size) }
                }
                if puzzle.kind.usesNumberPad {
                    ForEach(0..<10, id: \.self) { digit in
                        key(KeyEquivalent(Character("\(digit)"))) { type(digit, highest: puzzle.symbols.max() ?? 9) }
                    }
                    key(.delete) { finishTyping(); model.erase() }
                    key("n") { model.toggleNoteMode() }
                }
                if puzzle.kind == .nonogram {
                    key(.return) {
                        guard let cell = model.selected else { return }
                        model.paint(cell, isFirst: true)
                        model.endPaint()
                    }
                }
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
        .onDisappear { waiting?.cancel() }
    }

    private func key(_ key: KeyEquivalent, _ modifiers: EventModifiers = [], action: @escaping () -> Void) -> some View {
        Button("", action: action).keyboardShortcut(key, modifiers: modifiers)
    }

    private func move(_ direction: KeyboardMove, size: Int) {
        finishTyping()
        guard !model.isLocked, model.session?.completed == false else { return }
        let cell = direction.from(model.selected, size: size)
        // In a number grid a tap only chooses the cell; in Nonogram it would paint it.
        if model.puzzle?.kind == .nonogram { model.selected = cell } else { model.tap(cell) }
    }

    private func type(_ digit: Int, highest: Int) {
        waiting?.cancel()
        if digits.highest != highest { digits = DigitEntry(highest: highest) }
        for value in digits.type(digit) { model.enter(value) }
        guard digits.pending != nil else { return }
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { finishTyping() }
        }
    }

    private func finishTyping() {
        waiting?.cancel()
        if let value = digits.finish() { model.enter(value) }
    }
}
