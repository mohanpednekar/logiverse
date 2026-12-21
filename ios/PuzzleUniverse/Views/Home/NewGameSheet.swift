import PuzzleCore
import SwiftUI

struct NewGameSheet: View {
    let kind: PuzzleKind
    let start: (Difficulty) -> Void
    @Environment(ProgressStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    PlanetBadge(kind: kind, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.displayName).font(.title.bold())
                        Text(kind.planetName).font(.subheadline).foregroundStyle(kind.color)
                    }
                }
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(kind.rules, id: \.self) { rule in
                        Label {
                            Text(rule).font(.subheadline)
                        } icon: {
                            Image(systemName: "sparkle").foregroundStyle(kind.color)
                        }
                    }
                }

                VStack(spacing: 12) {
                    ForEach(Difficulty.allCases) { difficulty in
                        Button { start(difficulty) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(difficulty.displayName).font(.headline)
                                    Text(detail(for: difficulty))
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                Spacer()
                                if let best = store.stats(for: kind).bestTimes[difficulty] {
                                    Label(best.clockString, systemImage: "trophy.fill")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.yellow)
                                }
                                DifficultyStars(difficulty: difficulty, color: kind.color)
                            }
                            .padding(16)
                            .background(kind.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(kind.color.opacity(0.3)))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func detail(for difficulty: Difficulty) -> String {
        switch (kind, difficulty) {
        case (.sudoku, .easy): "9×9 · lots of clues, no guessing"
        case (.sudoku, .medium): "9×9 · fewer clues, still no guessing"
        case (.sudoku, .hard): "9×9 · minimal clues, deep deductions"
        case (.magicSquare, .easy): "3×3 · the ancient Lo Shu size, pure logic"
        case (.magicSquare, .medium): "4×4 · solvable by line totals alone"
        case (.magicSquare, .hard): "4×4 · fewest clues, deep deductions"
        case (.maze, .easy): "7×7 · long winding corridors"
        case (.maze, .medium): "10×10 · more forks"
        case (.maze, .hard): "13×13 · dead ends everywhere"
        case (.futoshiki, _), (.takuzu, _), (.nonogram, _), (.latinSquare, _):
            sizeLabel(difficulty) + (difficulty == .hard ? " · fewest clues" : " · solvable by pure logic")
        }
    }

    private func sizeLabel(_ difficulty: Difficulty) -> String {
        let n: Int
        switch (kind, difficulty) {
        case (.futoshiki, .easy): n = 4
        case (.futoshiki, .medium): n = 5
        case (.futoshiki, .hard): n = 6
        case (.takuzu, .easy): n = 6
        case (.takuzu, .medium): n = 8
        case (.takuzu, .hard): n = 10
        case (.nonogram, .easy): n = 5
        case (.nonogram, .medium): n = 8
        case (.nonogram, .hard): n = 10
        case (.latinSquare, .easy): n = 5
        case (.latinSquare, .medium): n = 6
        case (.latinSquare, .hard): n = 7
        case (.magicSquare, .easy): n = 3
        case (.magicSquare, _): n = 4
        default: n = 9
        }
        return "\(n)×\(n)"
    }
}
