import Foundation

/// Converts a map point into the normalized initial offset of a two-axis scroll view.
/// The visible target is centered when possible and clamped near content boundaries.
public enum ExpeditionMapCamera {
    public static func anchor(point: Double, extent: Double, viewport: Double,
                              scale: Double, padding: Double) -> Double {
        let content = extent * scale + padding * 2
        guard viewport > 0, content > viewport else { return 0.5 }
        let target = point * scale + padding
        return min(1, max(0, (target - viewport / 2) / (content - viewport)))
    }
}
