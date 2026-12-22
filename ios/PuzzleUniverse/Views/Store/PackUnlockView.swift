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
            Text("You've had the first \(purchases.rules.freeLevelsPerPack) for free. Keep going with the whole pack, or with Plus for every pack.")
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
                Label("Every pack with Plus", systemImage: "sparkles")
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
                Text("Every 7 days in a row on the dailies earns a key that opens one level.")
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
            PlusView(reason: "Plus opens every pack, including new ones.")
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
            PlusView(reason: "Dailies older than a week are in Plus. The last 7 days are free.")
        case .difficulty:
            if let adUnlock {
                AdUnlockView(onUnlock: adUnlock)
            } else {
                PlusView(reason: "Galactic and Cosmic puzzles are in Plus. Lunar, Solar and Stellar are free.")
            }
        case .feature:
            PlusView(reason: "Plus adds skies, deeper stats and extra daily puzzles for fun. Nothing in it changes how puzzles play.")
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

/// A Galactic or Cosmic attempt for a free player: get Plus, or watch an ad that uses one of
/// up to ten ad unlocks (one comes back each hour). Plus players never see this.
struct AdUnlockView: View {
    let onUnlock: () -> Void
    @Environment(ProgressStore.self) private var store
    @State private var showAd = false
    @State private var showPlus = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let bank = store.adChargesNow
            let left = bank.stored
            let today = DayKey(date: store.now())
            let free = store.freeAttemptsLeft(today: today)
            VStack(alignment: .leading, spacing: 16) {
                Text("Galactic and Cosmic are in Plus")
                    .font(.title2.bold())
                    .padding(.trailing, 36)
                Text("You can also watch a short ad to play this one. Scores, times and streaks work the same either way.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                if free > 0 {
                    // A streak perk: no ad. Starting is navigation; the game plays `confirm`.
                    Button {
                        if store.spendFreeAttempt(today: today) { onUnlock() }
                    } label: {
                        Text("Play free: \(free) streak \(free == 1 ? "attempt" : "attempts") left today")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.orange.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ad-unlock-free")
                } else {
                    Text("A 7-day streak brings an ad-free attempt every day, and more as it grows. A Nebula streak adds more on top.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Label("\(left) of \(AdCharges.capacity) ad unlocks left", systemImage: "play.rectangle.fill")
                    .font(.headline.monospacedDigit())
                    .accessibilityIdentifier("ad-unlock-charges")
                if let next = bank.nextRefill(at: store.now()) {
                    Text("One more comes back \(next.formatted(.relative(presentation: .named))).")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .accessibilityIdentifier("ad-unlock-next")
                }
                // Starting the ad is navigation; the game's own `confirm` plays when it opens.
                Button { showAd = true } label: {
                    Text(left > 0 ? "Watch an ad to play" : "No ad unlocks left")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.difficultyTint.opacity(left > 0 ? 0.9 : 0.25),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(left > 0 ? .black : .white)
                }
                .buttonStyle(.plain)
                .disabled(left == 0)
                .accessibilityIdentifier("ad-unlock-watch")
                Button { showPlus = true } label: {
                    Label("Every level, no ads, with Plus", systemImage: "sparkles")
                        .font(.footnote.weight(.semibold))
                }
                .accessibilityIdentifier("ad-unlock-plus")
            }
            .padding(24)
        }
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .fullScreenCover(isPresented: $showAd) {
            HintAdView(message: "Your puzzle is on its way.", waiting: "Play in", reward: "Play now",
                       plusPitch: "Every level, no ads, with Plus",
                       plusReason: "Galactic and Cosmic are in Plus, with no ads. You can also watch an ad for one attempt.") { earned in
                showAd = false
                if earned, store.spendAdCharge() { onUnlock() }
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusView(reason: "Galactic and Cosmic are in Plus, with no ads. You can also watch an ad for one attempt.")
                .presentationBackground(.ultraThinMaterial)
        }
    }
}
