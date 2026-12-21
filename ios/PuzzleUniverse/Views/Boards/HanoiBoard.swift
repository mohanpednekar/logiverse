import PuzzleCore
import SwiftUI

/// Tower of Hanoi: three pegs with discs, smallest on top. Tap a peg to pick up its top disc,
/// then another peg to put it down. The ringed peg is where every disc must end.
struct HanoiBoard: View {
    let session: GameSession
    let selected: Int?
    var hintCells: Set<Int> = []
    let onTap: (Int) -> Void

    private var puzzle: Puzzle { session.puzzle }
    private var discs: Int { puzzle.size }
    private var target: Int { puzzle.layout.flatMap { $0.count > discs + 1 ? $0[discs + 1] : nil } ?? 2 }
    private var pegOf: [Int] { (0..<discs).map { session.entries[$0] ?? 0 } }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width / 3
            let height = geo.size.height
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { peg in
                    pegView(peg, width: width, height: height)
                        .frame(width: width, height: height)
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(peg) }
                        .hintGlow(hintCells.contains(peg), cornerRadius: 12)
                }
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
    }

    @ViewBuilder
    private func pegView(_ peg: Int, width: CGFloat, height: CGFloat) -> some View {
        let stack = (0..<discs).filter { pegOf[$0] == peg }.sorted(by: >) // bottom (largest) first
        let discHeight = min(height * 0.7 / CGFloat(discs), 28)
        let lifted = selected == peg
        ZStack(alignment: .bottom) {
            // The peg.
            Capsule()
                .fill(peg == target ? puzzle.kind.color : Theme.gridLineBold)
                .frame(width: 6, height: height * 0.82)
            // The base, ringed on the target peg.
            Capsule()
                .fill(Theme.panel)
                .overlay(Capsule().strokeBorder(peg == target ? puzzle.kind.color : Theme.panelStroke, lineWidth: peg == target ? 2.5 : 1))
                .frame(width: width * 0.9, height: 10)
            VStack(spacing: 2) {
                ForEach(Array(stack.enumerated().reversed()), id: \.element) { position, disc in
                    discView(disc, width: width, height: discHeight)
                        .offset(y: lifted && position == stack.count - 1 ? -discHeight * 1.2 : 0)
                }
            }
            .padding(.bottom, 12)
        }
        .frame(width: width, height: height, alignment: .bottom)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: pegOf)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: lifted)
        .accessibilityElement()
        .accessibilityLabel("Peg \(peg + 1)\(peg == target ? ", the ringed peg" : ""), \(stack.isEmpty ? "empty" : "discs \(stack.reversed().map { "\($0 + 1)" }.joined(separator: ", ")) from the top")\(lifted ? ", picked up" : "")")
        .accessibilityIdentifier("hanoi-peg-\(peg)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap(peg) }
    }

    private func discView(_ disc: Int, width: CGFloat, height: CGFloat) -> some View {
        let fraction = 0.3 + 0.65 * CGFloat(disc + 1) / CGFloat(discs)
        let hue = Double(disc) / Double(max(discs, 1))
        return Capsule()
            .fill(Color(hue: 0.08 + hue * 0.75, saturation: 0.55, brightness: 0.95))
            .frame(width: width * fraction, height: height)
            .overlay(Capsule().strokeBorder(.black.opacity(0.2), lineWidth: 1))
    }
}
