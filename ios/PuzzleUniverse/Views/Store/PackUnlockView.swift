import PuzzleCore
import SwiftUI

/// Ways to open the rest of a pack: buy it, get Plus, or use a streak key on the next level.
/// Shown inside the pack sheet, and on its own when "Next level" reaches a locked level.
struct PackUnlockPanel: View {
    let pack: PuzzlePack
    let today: DayKey
    /// Called after a key opens a level, with that level.
    var keyUsed: (PackLevel) -> Void = { _ in }
    @Environment(ProgressStore.self) private var store
    @Environment(Purchases.self) private var purchases
    @State private var showPlus = false
    @State private var busy = false
    @State private var message: String?

    private var kind: PuzzleKind { pack.kinds.first ?? .sudoku }

    var body: some View {
        let policy = purchases.policy(for: store)
        let locked = pack.levels.filter { !policy.access(to: $0.ref).isPlayable }
        let keys = store.keysAvailable(today: today)
        VStack(alignment: .leading, spacing: 10) {
            Label("\(locked.count) more level\(locked.count == 1 ? "" : "s") to unlock", systemImage: "lock.open.fill")
                .font(.headline)
                .foregroundStyle(kind.color)
            Text("You've had the first \(purchases.rules.freeLevelsPerPack) for free. Keep going with the whole pack, or get every pack with Logiverse Infinity.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)

            if let item = purchases.item(forPack: pack.id) {
                Button { buy(item) } label: {
                    Text("Unlock this pack · \(item.displayPrice)")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(kind.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .disabled(busy)
                .accessibilityIdentifier("pack-buy")
            } else {
                Text(purchases.hasLoaded ? "This pack isn't for sale right now." : "Loading price…")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
            }

            Button { showPlus = true } label: {
                Label("Every pack with Logiverse Infinity", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.panelStroke))
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("pack-get-plus")

            if keys > 0, let next = locked.first {
                Button { useKey(on: next) } label: {
                    Label("Use a streak key on level \(next.number) (\(keys) left)", systemImage: "key.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.orange.opacity(0.4)))
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("pack-use-key")
            } else {
                Text("Every 7 days in a row on the Daily Challenge earns a key that opens one level.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let message {
                Text(message).font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
            if purchases.isTestStore {
                Label("Test store: no charge.", systemImage: "testtube.2")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }
        }
        .padding(14)
        .cosmicCard(kind.color, radius: 16)
        .accessibilityIdentifier("pack-unlock")
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Logiverse Infinity opens every pack, including new ones.")
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private func buy(_ item: StoreItem) {
        busy = true
        Task {
            let outcome = await purchases.buy(item)
            busy = false
            switch outcome {
            case .pending: message = "Waiting for approval. The pack opens as soon as it's approved."
            case .failed(let text): message = text
            case .purchased, .cancelled: message = nil
            }
        }
    }

    private func useKey(on level: PackLevel) {
        guard store.useKey(on: level.ref, today: today) else { return }
        // A level opened for good with something the player earned (see HAPTICS.md).
        Haptics.shared.play(.unlock)
        keyUsed(level)
    }
}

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
        case .pack(let id):
            if let pack = PackCatalog.bundled.pack(id: id) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(pack.name).font(.title2.bold()).padding(.top, 24).padding(.trailing, 36)
                        PackUnlockPanel(pack: pack, today: DayKey(date: store.now()))
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
                .overlay(alignment: .topTrailing) { SheetCloseButton() }
            }
        case .archive:
            PlusView(reason: "Daily challenges older than a week come with Logiverse Infinity. The last 7 days are free.")
        case .difficulty:
            if let adUnlock {
                AdUnlockView(difficulty: attemptDifficulty, onUnlock: adUnlock)
            } else {
                PlusView(reason: "Galactic and Cosmic puzzles come with Logiverse Infinity. Lunar, Solar and Stellar are free.")
            }
        case .feature:
            PlusView(reason: "Logiverse Infinity adds skies, deeper stats and extra daily challenges for fun. Nothing in it changes how puzzles play.")
        case .odyssey:
            OdysseyView(reason: "This star system is in Logiverse Odyssey. Your route and everything you've explored are kept.")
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
struct AdUnlockView: View {
    let difficulty: Difficulty
    let onUnlock: () -> Void
    @Environment(ProgressStore.self) private var store
    @State private var showAd = false
    @State private var showPlus = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let bank = store.tokensNow
            let tokens = bank.stored
            let cost = TokenBank.cost(for: difficulty) ?? 2
            let today = DayKey(date: store.now())
            let free = store.freeAttemptsLeft(today: today)
            VStack(alignment: .leading, spacing: 16) {
                Text("Galactic and Cosmic come with Logiverse Infinity")
                    .font(.title2.bold())
                    .padding(.trailing, 36)
                Text("You can still play this one. Scores, times and streaks work the same either way.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                // Starting is navigation in every case; the game's own `confirm` plays when it opens.
                if free > 0 {
                    unlockButton("Play free: \(free) streak \(free == 1 ? "attempt" : "attempts") left today",
                                 tint: .orange, id: "ad-unlock-free") {
                        if store.spendFreeAttempt(today: today) { onUnlock() }
                    }
                }
                unlockButton(tokens >= cost ? "Play for \(cost) tokens" : "\(difficulty.displayName) takes \(cost) tokens",
                             tint: Theme.difficultyTint, enabled: tokens >= cost, id: "ad-unlock-tokens") {
                    if store.spendTokens(cost) { onUnlock() }
                }
                Label("\(tokens) of \(TokenBank.capacity) tokens", systemImage: "circle.hexagongrid.fill")
                    .font(.headline.monospacedDigit())
                    .accessibilityIdentifier("ad-unlock-charges")
                if let next = bank.nextRefill(at: store.now()) {
                    Text("One more comes back \(next.formatted(.relative(presentation: .named))). Galactic takes 2, Cosmic 3, a hint or a Check 1.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ad-unlock-next")
                }
                if free == 0 {
                    Text("A 7-day streak brings an ad-free attempt every day, and more as it grows. A Nebula streak adds more on top.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Ads only when short. Every cost is below an ad's five, so one ad always covers it.
                if tokens < cost {
                    Button { showAd = true } label: {
                        Label("Watch an ad for \(TokenBank.perAd) tokens and play", systemImage: "play.rectangle.fill")
                            .font(.footnote.weight(.semibold))
                    }
                    .accessibilityIdentifier("ad-unlock-watch")
                }
                Button { showPlus = true } label: {
                    Label("Every level, no ads, with Logiverse Infinity", systemImage: "sparkles")
                        .font(.footnote.weight(.semibold))
                }
                .accessibilityIdentifier("ad-unlock-plus")
            }
            .padding(24)
        }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .fullScreenCover(isPresented: $showAd) {
            HintAdView(message: "\(TokenBank.perAd) tokens are on their way, and this attempt uses \(TokenBank.cost(for: difficulty) ?? 2).",
                       waiting: "Play in", reward: "Play now",
                       plusPitch: "Every level, no ads, with Logiverse Infinity",
                       plusReason: "Galactic and Cosmic come with Logiverse Infinity, with no tokens needed. You can also use tokens for one attempt.") { earned in
                showAd = false
                if earned {
                    store.earnAdTokens()
                    if store.spendTokens(TokenBank.cost(for: difficulty) ?? 2) { onUnlock() }
                }
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Galactic and Cosmic come with Logiverse Infinity, with no tokens needed. You can also use tokens for one attempt.")
                .presentationBackground(.ultraThinMaterial)
        }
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
