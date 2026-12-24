import PuzzleCore
import SwiftUI

/// The short ad a free player watches when they're out of tokens: it brings `TokenBank.perAd`
/// tokens, which then pay for what they asked for. Hints stay unlimited, and the game clock is
/// paused while the ad shows, so it never costs time.
///
/// Release builds show a Google AdMob rewarded ad over this screen (`RewardedAdPlayer`). DEBUG
/// builds and UI tests show a placeholder with the same flow (wait, then reward).
struct HintAdView: View {
    /// What the ad pays for, in the words on screen. Hints by default; an ad-unlocked Galactic or
    /// Cosmic attempt uses the same flow.
    var message = "\(TokenBank.perAd) photons are on their way, and your hint uses one. The clock is paused."
    var waiting = "Hint in"
    var reward = "See your hint"
    var plusPitch = "More photons, no ads with Logiverse Infinity"
    var plusReason = "Logiverse Infinity has a bank of 30 photons with one refill every 20 minutes. Hints cost one photon."
    /// Called with true when the player sat through the ad and earned the reward.
    let finish: (Bool) -> Void
    #if DEBUG
    @State private var secondsLeft = 5
    #else
    @State private var player = RewardedAdPlayer()
    @State private var unavailable = false
    #endif
    @State private var musicSuppression = UUID()
    @State private var showPlus = false
    @State private var finished = false

    private func finishOnce(_ earned: Bool) {
        guard !finished else { return }
        finished = true
        finish(earned)
    }

    var body: some View {
        ZStack {
            StarfieldBackground(accent: Theme.hint)
            VStack(spacing: 20) {
                HStack {
                    Text("Ad")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.15), in: Capsule())
                    Spacer()
                    Button("Not now") {
                        #if !DEBUG
                        player.cancel()
                        #endif
                        finishOnce(false)
                    }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("hint-ad-cancel")
                }

                Spacer()
                #if DEBUG
                AdSlot()
                #else
                if unavailable {
                    Text("No ad is available right now. Please try again later.")
                        .font(.headline).multilineTextAlignment(.center)
                } else {
                    ProgressView("Loading the ad…")
                }
                #endif
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                Spacer()

                #if DEBUG
                Button { finishOnce(true) } label: {
                    Text(secondsLeft > 0 ? "\(waiting) \(secondsLeft)…" : reward)
                        .font(.headline.monospacedDigit())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.hint.opacity(secondsLeft > 0 ? 0.25 : 0.9),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(secondsLeft > 0 ? .white : .black)
                }
                .buttonStyle(.plain)
                .disabled(secondsLeft > 0)
                .accessibilityIdentifier("hint-ad-done")
                #endif

                Button { showPlus = true } label: {
                    Label(plusPitch, systemImage: "sparkles")
                        .font(.footnote.weight(.semibold))
                }
                .accessibilityIdentifier("hint-ad-plus")
            }
            .padding(24)
        }
        .onAppear { GameMusic.shared.suppress(musicSuppression, true) }
        .onDisappear { GameMusic.shared.suppress(musicSuppression, false) }
        #if DEBUG
        .task {
            while secondsLeft > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                secondsLeft -= 1
            }
        }
        #else
        .onAppear {
            player.play { earned in
                if let earned { finishOnce(earned) } else { unavailable = true }
            }
        }
        #endif
        .sheet(isPresented: $showPlus) {
            PlusView(reason: plusReason)
                .presentationBackground(.ultraThinMaterial)
        }
        // A full-screen cover doesn't take these from the page under it.
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

#if DEBUG
/// Where the ad goes in a release build.
private struct AdSlot: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Theme.panel)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.panelStroke))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: "play.rectangle.fill").font(.largeTitle).foregroundStyle(.white.opacity(0.5))
                    Text("Ad placeholder").font(.footnote).foregroundStyle(.white.opacity(0.5))
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .accessibilityLabel("Advertisement")
    }
}
#endif
