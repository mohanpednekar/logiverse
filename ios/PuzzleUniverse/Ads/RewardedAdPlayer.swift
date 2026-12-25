// DEBUG builds and UI tests keep the placeholder in `HintAdView`; release builds show AdMob.
#if !DEBUG
import GoogleMobileAds
import UIKit

/// One Google AdMob rewarded ad. It keeps its own task rather than a view's: the ad covers the
/// view that asked for it, which would cancel a `.task`.
@MainActor
final class RewardedAdPlayer: NSObject, FullScreenContentDelegate {
    private var loadedAd: RewardedAd?
    private var waiting: CheckedContinuation<Bool?, Never>?
    private var earned = false
    private var started = false
    private var cancelled = false
    private let musicSuppression = UUID()

    /// Loads and shows an ad, once. `done` gets true if the reward was earned, false if the ad
    /// was closed early, nil if there was no ad to show.
    func play(_ done: @escaping @MainActor (Bool?) -> Void) {
        guard !started else { return }
        started = true
        Task {
            let result = await show()
            if !cancelled { done(result) }
        }
    }

    /// The player left before the ad appeared.
    func cancel() { cancelled = true }

    private func show() async -> Bool? {
        MobileAds.shared.start(completionHandler: nil)
        guard let unit = Bundle.main.object(forInfoDictionaryKey: "LogiverseRewardedAdUnit") as? String,
              let ad = try? await RewardedAd.load(with: unit, request: Request()),
              !cancelled, let presenter = Self.presenter() else { return nil }
        loadedAd = ad
        ad.fullScreenContentDelegate = self
        GameMusic.shared.suppress(musicSuppression, true)
        defer { GameMusic.shared.suppress(musicSuppression, false) }
        return await withCheckedContinuation { continuation in
            waiting = continuation
            ad.present(from: presenter) { [weak self] in self?.earned = true }
        }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { resume(earned) }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { resume(nil) }

    private func resume(_ result: Bool?) {
        waiting?.resume(returning: result)
        waiting = nil
        loadedAd = nil
    }

    /// The controller on top, which is the ad's own cover.
    private static func presenter() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
#endif
