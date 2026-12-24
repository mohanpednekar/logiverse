/// A single source-level kill switch for both native targets. Do not enable until
/// the internal signed phone/iPad and Watch admission paths have been verified.
public enum CanonicalOnlineRollout {
    public static let isEnabled = false

    /// No canonical writer exists in today's standalone Watch app. A local
    /// tiny-puzzle save must never become a writable fallback for online play.
    public static func allowsLocalWatchPractice(onlineEnabled: Bool, forceLock: Bool = false) -> Bool {
        !onlineEnabled && !forceLock
    }
}
