import PuzzleCore
import SwiftUI

/// The board and its plain tools for friend play: no Hint, no Check and no Restart, so nobody
/// gets help the others don't. What a command does is the caller's business.
struct FriendBoard: View {
    let session: GameSession
    @Binding var input: BoardInput
    var locked = false
    /// Runs a command; false when it didn't go through.
    let perform: @MainActor (CanonicalBoardAction) -> Bool

    private var kind: PuzzleKind { session.puzzle.kind }

    var body: some View {
        VStack(spacing: 14) {
            PuzzleBoard(session: session, selected: input.selected, conflicts: session.conflicts,
                        onTap: { tap($0) }, onPaint: { paint($0, isFirst: $1) })
                .allowsHitTesting(!locked)
                .frame(maxWidth: 640)
            controls
                .frame(maxWidth: 560)
                .disabled(locked || session.completed)
        }
        .padding(.horizontal, 12)
    }

    private func tap(_ cell: Int) {
        let before = input.selected
        if let action = input.tap(cell, on: session) {
            run(action)
        } else if input.selected != before, input.selected != nil {
            Haptics.shared.play(.select)
        }
    }

    private func paint(_ cell: Int, isFirst: Bool) {
        if let action = input.paint(cell, isFirst: isFirst, on: session) { run(action) }
    }

    private func run(_ action: CanonicalBoardAction) {
        if perform(action) { Haptics.shared.play(action.haptic) }
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 10) {
            ToolButton(title: "Undo", symbol: "arrow.uturn.backward", tint: kind.color,
                       costSeconds: session.nextUndoPenaltySeconds) { run(.undo) }
                .disabled(!session.canUndo)
            if kind.usesNumberPad {
                ToolButton(title: "Erase", symbol: "eraser", tint: kind.color) {
                    if let action = input.erase(on: session) { run(action) }
                }
                ToolButton(title: "Notes", symbol: input.noteMode ? "pencil.circle.fill" : "pencil.circle",
                           tint: kind.color, isOn: input.noteMode) {
                    input.noteMode.toggle()
                    Haptics.shared.play(.toggle)
                }
            }
        }
        if kind.usesNumberPad {
            NumberPad(session: session, tint: kind.color, noteMode: input.noteMode) { value in
                if let action = input.enter(value, on: session) { run(action) }
            }
        } else if kind == .nonogram {
            Picker("Paint mode", selection: $input.paintMode) {
                Label("Fill", systemImage: "square.fill").tag(PaintMode.fill)
                Label("Cross", systemImage: "xmark").tag(PaintMode.cross)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            .onChange(of: input.paintMode) { _, _ in Haptics.shared.play(.toggle) }
        } else if kind == .mapColouring {
            ColourTray(colours: session.puzzle.symbols, selected: input.brush) { choose($0) }
        } else if kind == .shapeFit {
            PieceTray(pieces: session.puzzle.shapePieces, selected: input.brush,
                      placed: session.completedGroups) { choose($0) }
        } else if let limit = session.puzzle.moveLimit {
            Text("Moves: \(session.movesMade) of \(limit)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(kind.color)
        }
    }

    private func choose(_ piece: Int) {
        guard piece != input.brush else { return }
        input.brush = piece
        Haptics.shared.play(.toggle)
    }
}
