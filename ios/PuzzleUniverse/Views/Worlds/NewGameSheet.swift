import PuzzleCore
import SwiftUI

struct NewGameSheet: View {
    let kind: PuzzleKind
    let start: (Difficulty) -> Void
    /// Carries on with an unfinished game, by its puzzle's id.
    var resume: (String) -> Void = { _ in }
    /// Starts a Galactic or Cosmic game that an ad has just unlocked.
    var startAdUnlocked: (Difficulty) -> Void = { _ in }
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showRules = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    PlanetBadge(kind: kind, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.displayName).font(.title.bold())
                        Text(kind.planetName).font(.subheadline).foregroundStyle(kind.color)
                    }
                }
                .padding(.top, 20)
                .padding(.trailing, 36)

                Text(kind.tagline)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)

                UnfinishedGames(games: store.unfinishedGames(of: kind), resume: resume)

                VStack(spacing: 10) {
                    ForEach(Difficulty.allCases) { difficulty in
                        let prior = store.prerequisite(for: kind, difficulty: difficulty)
                        let locked = prior != nil
                        let cost = purchases.policy(for: store).attemptCost(difficulty)
                        // A level in Plus offers Plus or an ad here rather than closing the sheet.
                        Button {
                            if !locked { start(difficulty) }
                        } label: {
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
                                if locked {
                                    Label("Clear \(prior?.displayName ?? "")", systemImage: "lock.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color(red: 1.0, green: 0.80, blue: 0.36))
                                }
                                if !locked && cost > 0 { Label("\(cost)", systemImage: "sun.max.fill").font(.caption) }
                                DifficultyBadge(difficulty: difficulty, color: kind.color, showsLabel: false)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(kind.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(kind.color.opacity(0.3)))
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(locked || !purchases.hasLoaded)
                        .accessibilityLabel(rowLabel(difficulty, locked: locked))
                        .accessibilityIdentifier("new-game-\(difficulty.rawValue)")
                    }
                }

                // Reading the rules is not playing: no haptic.
                DisclosureGroup(isExpanded: $showRules) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(kind.rules, id: \.self) { rule in
                            Label {
                                Text(rule).font(.subheadline)
                            } icon: {
                                Image(systemName: "sparkle").foregroundStyle(kind.color)
                            }
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text("How to play").font(.subheadline.weight(.semibold))
                }
                .tint(kind.color)

                if let credit = kind.credit {
                    Text(credit)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("credit-\(kind.rawValue)")
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
    }

    /// What VoiceOver reads for a difficulty row: name, board details, best time and Plus status.
    private func rowLabel(_ difficulty: Difficulty, locked: Bool) -> String {
        var parts = [difficulty.displayName, detail(for: difficulty)]
        if let best = store.stats(for: kind).bestTimes[difficulty] { parts.append("best time \(best.clockString)") }
        if let prior = store.prerequisite(for: kind, difficulty: difficulty) { parts.append("Clear \(prior.displayName) first") } else { let cost = purchases.policy(for: store).attemptCost(difficulty); parts.append(cost == 0 ? "No photon cost" : "\(cost) photon\(cost == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }

    private func detail(for difficulty: Difficulty) -> String {
        switch (kind, difficulty) {
        case (_, .beginner): beginnerDetail
        case (.sudoku, .easy): "9×9 · lots of clues, no guessing"
        case (.sudoku, .medium): "9×9 · fewer clues, still no guessing"
        case (.sudoku, .hard): "9×9 · minimal clues, deep deductions"
        case (.magicSquare, .easy): "3×3 · the ancient Lo Shu size, pure logic"
        case (.magicSquare, .medium): "4×4 · solvable by line totals alone"
        case (.magicSquare, .hard): "4×4 · fewest clues, deep deductions"
        case (.maze, .easy): "7×7 · long winding corridors"
        case (.maze, .medium): "10×10 · more forks"
        case (.maze, .hard): "13×13 · dead ends everywhere"
        case (.pegSolitaire, .easy): "21 holes · 6 jumps to clear"
        case (.pegSolitaire, .medium): "33-hole English board · 9 jumps"
        case (.pegSolitaire, .hard): "37-hole French board · 13 jumps"
        case (.shapeFit, .easy): "5×5 · 4 pieces"
        case (.shapeFit, .medium): "6×6 · 5 pieces"
        case (.shapeFit, .hard): "7×7 · 7 pieces, like the tangram"
        case (.sowing, .easy): "7 pits · 3 more sowings than the fewest"
        case (.sowing, .medium): "11 pits · 2 more than the fewest"
        case (.sowing, .hard): "11 pits, more seeds · 1 more than the fewest"
        case (.queens, .easy): "6×6 · 6 queens, pure logic"
        case (.queens, .medium): "7×7 · 7 queens, pure logic"
        case (.queens, .hard): "8×8 · Bezzel's eight, fewest queens given"
        case (.mapColouring, .easy): "6×6 · 10 regions, pure logic"
        case (.mapColouring, .medium): "7×7 · 14 regions, pure logic"
        case (.mapColouring, .hard): "9×9 · 22 regions, fewest colours given"
        case (.knightsTour, .easy): "5×5 · 25 squares, pure logic"
        case (.knightsTour, .medium): "6×6 · 36 squares, pure logic"
        case (.knightsTour, .hard): "6×6 · only 8 numbers given"
        case (.storehouseSowing, .easy): "2 rows of 3 pits · 3 more sowings than the fewest"
        case (.storehouseSowing, .medium): "2 rows of 4 · 2 more than the fewest"
        case (.storehouseSowing, .hard): "2 rows of 5 · 1 more than the fewest"
        case (.towerOfHanoi, .easy): "4 discs · 2 spare moves"
        case (.towerOfHanoi, .medium): "5 discs · 1 spare move"
        case (.towerOfHanoi, .hard): "6 discs · not a move to spare"
        case (.waterJugs, .easy): "3 jugs · 2 spare pours"
        case (.waterJugs, .medium): "3 bigger jugs · 1 spare pour"
        case (.waterJugs, .hard): "3 jugs, deep targets · no spare pours"
        case (.skyscrapers, .easy): "4×4 · pure logic"
        case (.skyscrapers, .medium): "5×5 · pure logic"
        case (.skyscrapers, .hard): "6×6 · fewest clues"
        case (.kropki, .easy): "4×4 · pure logic"
        case (.kropki, .medium): "5×5 · pure logic"
        case (.kropki, .hard): "6×6 · fewest numbers given"
        case (.jigsawSudoku, .easy): "6×6 · pure logic"
        case (.jigsawSudoku, .medium): "7×7 · pure logic"
        case (.jigsawSudoku, .hard): "8×8 · fewest numbers given"
        case (.sumCages, .easy): "6×6 · small cages"
        case (.sumCages, .medium): "6×6 · bigger cages"
        case (.sumCages, .hard): "9×9 · bigger cages"
        case (.cageMath, .easy): "4×4 · + and − only"
        case (.cageMath, .medium): "5×5 · all four signs"
        case (.cageMath, .hard): "6×6 · all four signs, deeper logic"
        case (.lightUp, .easy): "7×7 · pure logic"
        case (.lightUp, .medium): "8×8 · fewer numbers"
        case (.lightUp, .hard): "10×10 · fewest numbers"
        case (.slidingTiles, .easy): "3×3 · 8–10 moves minimum"
        case (.slidingTiles, .medium): "3×3 · 12–15 moves minimum"
        case (.slidingTiles, .hard): "3×3 · 18–21 moves minimum"
        case (.slidingTiles, .expert): "3×3 · 24–28 moves minimum"
        case (.loneNumbers, .easy): "5×5 · pure logic"
        case (.loneNumbers, .medium): "6×6 · pure logic"
        case (.loneNumbers, .hard): "8×8 · deeper logic"
        case (.skyscrapers, .expert): "7×7 · fewest clues"
        case (.kropki, .expert): "7×7 · fewest numbers given"
        case (.jigsawSudoku, .expert): "9×9 · fewest numbers given"
        case (.sumCages, .expert): "9×9 · the biggest cages"
        case (.cageMath, .expert): "7×7 · all four signs, deepest logic"
        case (.lightUp, .expert): "12×12 · fewest numbers"
        case (.loneNumbers, .expert): "10×10 · deeper logic"
        case (.mapColouring, .expert): "10×10 · 26 regions, fewest colours given"
        case (.knightsTour, .expert): "6×6 · only 6 numbers given"
        case (.storehouseSowing, .expert): "2 rows of 5, more seeds · no spare sowings"
        case (.towerOfHanoi, .expert): "7 discs · not a move to spare"
        case (.waterJugs, .expert): "3 big jugs, deep targets · no spare pours"
        case (.queens, .expert): "10×10 · 10 queens, fewest given"
        case (.sudoku, .expert): "9×9 · as few clues as possible, beyond simple singles"
        case (.magicSquare, .expert): "5×5 · fewest clues, line totals only"
        case (.maze, .expert): "16×16 · a labyrinth of dead ends"
        case (.pegSolitaire, .expert): "37-hole French board · 16 jumps"
        case (.shapeFit, .expert): "8×8 · 8 pieces"
        case (.sowing, .expert): "11 pits, the most seeds · no spare sowings"
        case (.futoshiki, _), (.takuzu, _), (.nonogram, _), (.latinSquare, _):
            sizeLabel(difficulty) + (difficulty >= .hard ? " · fewest clues" : " · solvable by pure logic")
        }
    }

    /// Beginner: number grids are Easy with a third of the gaps filled in; the rest get a
    /// smaller board or more spare moves (see `PuzzleGenerator.beginner(from:)`).
    private var beginnerDetail: String {
        switch kind {
        case .sudoku: "9×9 · Solar with extra numbers filled in"
        case .futoshiki, .skyscrapers, .kropki, .cageMath: "4×4 · extra numbers filled in"
        case .takuzu: "6×6 · extra suns and moons filled in"
        case .latinSquare: "5×5 · extra numbers filled in"
        case .magicSquare: "3×3 · extra numbers filled in"
        case .knightsTour: "5×5 · extra steps filled in"
        case .jigsawSudoku, .sumCages: "6×6 · extra numbers filled in"
        case .nonogram: "5×5 · a small picture, pure logic"
        case .maze: "5×5 · short, open corridors"
        case .pegSolitaire: "21 holes · 4 jumps to clear"
        case .shapeFit: "5×5 · 4 pieces"
        case .sowing: "7 pits · 4 more sowings than the fewest"
        case .queens: "5×5 · 5 queens, pure logic"
        case .mapColouring: "5×5 · 7 regions, pure logic"
        case .storehouseSowing: "2 rows of 3 pits · 4 more sowings than the fewest"
        case .towerOfHanoi: "3 discs · 3 spare moves"
        case .waterJugs: "3 jugs · 3 spare pours"
        case .lightUp: "6×6 · pure logic"
        case .loneNumbers: "5×5 · pure logic"
        case .slidingTiles: "3×3 · 4–6 moves minimum"
        }
    }

    private func sizeLabel(_ difficulty: Difficulty) -> String {
        let n: Int
        switch (kind, difficulty) {
        case (.futoshiki, .easy): n = 4
        case (.futoshiki, .medium): n = 5
        case (.futoshiki, .hard): n = 6
        case (.futoshiki, .expert): n = 7
        case (.takuzu, .expert): n = 12
        case (.nonogram, .expert): n = 12
        case (.latinSquare, .expert): n = 8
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

/// Games of this type with time on the clock, wherever they were started, so one put away from
/// Today's Continue is always here (free play makes a new puzzle each time, so it's the only way
/// back to those). Nothing shows when there are none.
private struct UnfinishedGames: View {
    let games: [GameSession]
    let resume: (String) -> Void

    var body: some View {
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Continue").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(Array(games.enumerated()), id: \.element.puzzle.id) { index, game in
                    Button { resume(game.puzzle.id) } label: { row(game) }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Continue \(place(game)), \(game.puzzle.difficulty.displayName)" + (game.isTimed ? ", \(game.effectiveElapsed.clockString)" : ""))
                        .accessibilityIdentifier("unfinished-\(index)")
                }
                Text("New game").font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 8)
            }
        }
    }

    private func row(_ game: GameSession) -> some View {
        let color = game.puzzle.kind.color
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(place(game)) · \(game.puzzle.difficulty.displayName)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                ProgressView(value: game.progress).tint(color)
            }
            if game.isTimed {
                Text(game.effectiveElapsed.clockString)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
            }
            Image(systemName: "play.fill").foregroundStyle(color)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.panelStroke))
    }

    /// Where the game was started.
    private func place(_ game: GameSession) -> String {
        if let day = game.dailyDay {
            return "Daily, \(day.date().formatted(.dateTime.day().month(.abbreviated)))"
        }
        guard let level = game.packLevel else { return "Free play" }
        if let pack = PackCatalog.bundled.pack(id: level.packID) { return "\(pack.name) \(level.index + 1)" }
        return "Expedition site \(level.index + 1)"
    }
}
