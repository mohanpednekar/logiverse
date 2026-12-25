import PuzzleCore
import SwiftUI

/// The shared board of a SharePlay group solve.
struct GroupSolveScreen: View {
    private var group: GroupPlay { .shared }

    var body: some View {
        NavigationStack {
            ZStack {
                StarfieldBackground(accent: group.solve?.puzzle.kind.color ?? .purple)
                if group.needsUpdate {
                    Text("Update Logiverse to join this puzzle.")
                        .font(.headline)
                        .padding()
                } else if let solve = group.solve {
                    content(solve)
                }
            }
            .navigationTitle(group.solve?.puzzle.kind.displayName ?? "Solve together")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Leave") { group.close() } } }
            .onDisappear { Task { @MainActor in group.screenGone() } }
        }
    }

    private func content(_ solve: GroupSolve) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                if solve.session.completed {
                    Text("Solved together")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                } else if group.ended {
                    Text("SharePlay ended.").font(.headline)
                } else {
                    Label(solve.players.count == 1 ? "Just you so far" : "\(solve.players.count) solving",
                          systemImage: "person.2.fill")
                        .font(.subheadline)
                }
                Text(solve.session.effectiveElapsed.clockString)
                    .font(.title3.monospacedDigit().weight(.semibold))
            }
            if solve.isSynced {
                FriendBoard(session: solve.session,
                            input: Binding(get: { group.input }, set: { group.input = $0 }),
                            locked: group.ended || solve.session.completed, perform: group.perform)
                Spacer(minLength: 0)
            } else {
                Spacer()
                ProgressView("Getting the board…")
                Spacer()
            }
        }
    }
}
