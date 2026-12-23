import PuzzleCore
import SwiftUI

/// What a locked game route needs, shown instead of the game.
struct UnlockSheet: View {
    let lock: Lock
    /// Plays the locked Galactic or Cosmic attempt once an ad has unlocked it. Nil where an ad
    /// can't unlock the route.
    var adUnlock: (() -> Void)? = nil
    /// The level of the locked attempt, which sets its price in streak tokens.
    var attemptDifficulty: Difficulty = .hard
    @Environment(ProgressStore.self) private var store

    var body: some View {
        switch lock {
        case .pack:
            Text("World collections are now free to explore.").padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .archive:
            OdysseyView(reason: "Daily challenges older than a week come with Eternity or Infinity. The last 7 days are free.")
        case .difficulty:
            Text("This attempt needs tokens.").padding(40)
        case .prerequisite(let previous):
            Text("Clear \(previous.displayName) for this puzzle first.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .feature(.dailyExtras):
            OdysseyView(reason: "Unlock every extra daily puzzle with Eternity or Infinity.")
        case .feature:
            PlusView(reason: "Logiverse Infinity adds skies, deeper stats and extra daily challenges for fun. Competitive play is equal for everyone.")
        case .odyssey:
            OdysseyView(reason: "This star system is in Logiverse Eternity. Your route and everything you've explored are kept.")
        case .unavailable:
            Text("There's no puzzle for that day.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        case .ladder(let previous):
            Text("Solve all \(DailyChallenge.setSize) \(previous.displayName) puzzles of that day to open the next level.")
                .padding(40)
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
        }
    }
}

/// A Galactic or Cosmic attempt for a free player. In order: a streak attempt if they have one
/// today, then tokens from the hourly bank (two for Galactic, three for Cosmic). When too few
/// are left, an ad brings five more and pays from them.
/// Plus players never see this.
enum AttemptPayment { case tokens, streakAttempt, streakKey }

struct AdUnlockView: View {
    let difficulty: Difficulty
    let tokenCost: Int
    let allowVoucher: Bool
    let allowKey: Bool
    let onUnlock: (AttemptPayment) -> Void
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showAd = false
    @State private var showPlus = false
    @State private var generation: Int?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let bank = store.tokensNow
            let tokens = bank.stored
            let cost = tokenCost
            VStack(alignment: .leading, spacing: 16) {
                Text("Start \(difficulty.displayName)")
                    .font(.title2.bold()).padding(.trailing, 36)
                if allowVoucher {
                    unlockButton("Use a streak attempt", tint: .orange, id: "ad-unlock-free") { onUnlock(.streakAttempt) }
                }
                if allowKey {
                    unlockButton("Use a streak key", tint: .orange, id: "ad-unlock-key") { onUnlock(.streakKey) }
                }
                unlockButton(tokens >= cost ? "Play for \(cost) token\(cost == 1 ? "" : "s")" : "Need \(cost) token\(cost == 1 ? "" : "s")",
                             tint: Theme.difficultyTint, enabled: tokens >= cost, id: "ad-unlock-tokens") { onUnlock(.tokens) }
                Label("\(tokens) / \(bank.plan.capacity) tokens", systemImage: "circle.hexagongrid.fill")
                    .font(.headline.monospacedDigit()).accessibilityIdentifier("ad-unlock-charges")
                if let next = bank.nextRefill(at: store.now()) {
                    Text("One more comes back \(next.formatted(.relative(presentation: .named))).")
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).accessibilityIdentifier("ad-unlock-next")
                }
                if tokens < cost && !purchases.hasPlus {
                    Button { generation = store.saveGeneration; showAd = true } label: {
                        Label("Watch an ad for \(TokenBank.perAd) tokens and play", systemImage: "play.rectangle.fill")
                            .font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("ad-unlock-watch")
                }
                if !purchases.hasPlus {
                    Button { showPlus = true } label: {
                        Label("More tokens and no ads with Logiverse Infinity", systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("ad-unlock-plus")
                }
            }.padding(24)
        }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .fullScreenCover(isPresented: $showAd) {
            HintAdView(message: "\(TokenBank.perAd) tokens are on their way.", waiting: "Play in", reward: "Play now") { earned in
                showAd = false
                if earned && generation == store.saveGeneration && !purchases.hasPlus {
                    generation = nil
                    store.earnAdTokens()
                    onUnlock(.tokens)
                }
            }
        }
        .sheet(isPresented: $showPlus) { PlusView() }
    }

    private func unlockButton(_ title: String, tint: Color, enabled: Bool = true, id: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(tint.opacity(enabled ? 0.9 : 0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(enabled ? .black : .white)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(id)
    }
}
