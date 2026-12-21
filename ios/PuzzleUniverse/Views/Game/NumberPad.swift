import PuzzleCore
import SwiftUI

struct NumberPad: View {
    let session: GameSession
    let tint: Color
    let noteMode: Bool
    let onEnter: (Int) -> Void

    var body: some View {
        let n = session.puzzle.size
        HStack(spacing: n > 6 ? 6 : 10) {
            ForEach(1...n, id: \.self) { v in
                let remaining = n - session.entries.filter { $0 == v }.count
                Button { onEnter(v) } label: {
                    VStack(spacing: 2) {
                        Text("\(v)")
                            .font(.system(size: n > 6 ? 26 : 30, weight: noteMode ? .regular : .semibold, design: .rounded))
                            .foregroundStyle(noteMode ? tint : .white)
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
