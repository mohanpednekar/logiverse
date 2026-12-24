import PuzzleCore
import SwiftUI

struct NumberPad: View {
    let session: GameSession
    let tint: Color
    let noteMode: Bool
    var preferredColumns: Int? = nil
    let onEnter: (Int) -> Void

    var body: some View {
        let symbols = session.puzzle.symbols
        // How often each number appears in a finished grid: once per row in a Latin square
        // or Sudoku, once in total in a magic square.
        let perSymbol = max(1, session.puzzle.cellCount / symbols.count)
        // Up to nine keys fit one row; a 4×4 magic square's sixteen take two rows of eight,
        // and a 5×5 square's twenty-five take three rows of nine.
        let columns = max(1, min(symbols.count, preferredColumns ?? (symbols.count > 16 ? 9 : (symbols.count > 9 ? 8 : symbols.count))))
        let spacing: CGFloat = columns > 6 ? 6 : 10
        let fontSize: CGFloat = symbols.count > 16 ? 20 : (symbols.count > 9 ? 22 : (columns > 6 ? 26 : 30))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: spacing) {
            ForEach(symbols, id: \.self) { v in
                let remaining = perSymbol - session.entries.filter { $0 == v }.count
                Button { onEnter(v) } label: {
                    VStack(spacing: 2) {
                        Text("\(v)")
                            .font(.system(size: fontSize, weight: noteMode ? .regular : .semibold, design: .rounded))
                            .foregroundStyle(noteMode ? tint : .white)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text(remaining > 0 ? "\(remaining)" : "✓")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(noteMode ? tint.opacity(0.6) : Theme.panelStroke))
                }
                .buttonStyle(PressableStyle())
                .opacity(remaining > 0 || noteMode ? 1 : 0.4)
                .accessibilityLabel(noteMode ? "Note \(v)" : "\(v), \(remaining) remaining")
                .accessibilityIdentifier("number-pad-\(v)")
            }
        }
    }
}
