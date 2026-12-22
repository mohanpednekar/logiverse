import PuzzleCore
import SwiftUI

/// Water jugs: three jugs of known sizes. Tap a jug, then another to pour into it. Each jug
/// shows what it holds, its size, and the amount it must end with.
struct JugsBoard: View {
    let session: GameSession
    let selected: Int?
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var capacities: [Int] { Array((puzzle.layout ?? []).prefix(3)) }

    var body: some View {
        GeometryReader { geo in
            let largest = CGFloat(max(1, capacities.max() ?? 1))
            HStack(alignment: .bottom, spacing: geo.size.width * 0.06) {
                ForEach(0..<3, id: \.self) { jug in
                    jugView(jug, height: geo.size.height * 0.72 * CGFloat(capacity(jug)) / largest)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(jug) }
                        .hintGlow(hintCells.contains(jug), cornerRadius: 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.horizontal, 8)
        }
        .aspectRatio(1.3, contentMode: .fit)
    }

    private func capacity(_ jug: Int) -> Int { capacities.indices.contains(jug) ? capacities[jug] : 1 }

    @ViewBuilder
    private func jugView(_ jug: Int, height: CGFloat) -> some View {
        let water = session.entries[jug] ?? 0
        let size = capacity(jug)
        let goal = puzzle.solution[jug]
        let lifted = selected == jug
        VStack(spacing: 6) {
            Text("\(water) of \(size)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.given)
                .contentTransition(.numericText())
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.boardBackground)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(puzzle.kind.color.opacity(0.75))
                    .frame(height: height * CGFloat(water) / CGFloat(max(size, 1)))
                // A line at the amount to end with.
                Rectangle()
                    .fill(water == goal ? Theme.lineDone : .white.opacity(0.7))
                    .frame(height: 2)
                    .offset(y: -height * CGFloat(goal) / CGFloat(max(size, 1)))
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(lifted ? .white : Theme.gridLineBold, lineWidth: lifted ? 3 : 1.5)
            }
            .frame(height: height)
            .offset(y: lifted ? -8 : 0)
            Label("\(goal)", systemImage: water == goal ? "checkmark.circle.fill" : "target")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(water == goal ? Theme.lineDone : .white.opacity(0.7))
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: water)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: lifted)
        .accessibilityElement()
        .accessibilityLabel("Jug \(jug + 1), holds \(water) of \(size), needs \(goal)\(lifted ? ", picked up" : "")")
        .accessibilityIdentifier("jug-\(jug)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap(jug) }
    }
}
