import Foundation

/// Layout decisions depend on the current window's usable size, not on a device
/// model or interface orientation. Keeping these calculations platform-neutral
/// lets the geometry boundaries be tested without a simulator.
public enum AdaptiveDisplayLayout {
    public static let railWidth: Double = 80
    public static let gutter: Double = 24

    public static func usesSideBySide(width: Double, height: Double, accessibility: Bool = false) -> Bool {
        !accessibility && width.isFinite && height.isFinite && width >= 700 && height > 0 && width >= height * 1.12
    }

    /// Reserve the side navigation width when aligning the gutter with the
    /// centre of the complete window. The two panels stay useful at every size.
    public static func paneWidths(width: Double, rail: Double = 0, railOnLeading: Bool = false,
                                  leadingFraction: Double = 0.5) -> (leading: Double, trailing: Double) {
        let usable = width.isFinite ? max(0, width - gutter) : 0
        let fraction = min(0.65, max(0.35, leadingFraction))
        let correction = rail.isFinite ? (railOnLeading ? -rail : rail) / 2 : 0
        let leading = min(usable * 0.65, max(usable * 0.35, usable * fraction + correction))
        return (leading, usable - leading)
    }

    /// Reflow the same ordered buttons rather than shrink their touch targets.
    /// Compact portrait preserves the existing single-row pad where it fits.
    public static func numberColumns(symbols: Int, wide: Bool, height: Double) -> Int {
        guard symbols > 0 else { return 1 }
        if wide && height >= 380 {
            if symbols <= 9 { return min(3, symbols) }
            if symbols <= 16 { return 4 }
            return 5
        }
        if wide { return min(symbols, symbols <= 9 ? 5 : 9) }
        return symbols > 16 ? 9 : (symbols > 9 ? 8 : symbols)
    }
}
