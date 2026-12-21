import SwiftUI

/// The glow a hint puts on the cells it points at. It marks where to look and never shows a value.
struct HintGlow: ViewModifier {
    let isOn: Bool
    var cornerRadius: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .overlay {
                if isOn {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Theme.hint.opacity(0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Theme.hint, lineWidth: 2.5)
                        )
                        .shadow(color: Theme.hint.opacity(0.7), radius: 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: isOn)
            .accessibilityHint(isOn ? "The hint points here" : "")
    }
}

extension View {
    /// Highlights a cell the current hint points at.
    func hintGlow(_ isOn: Bool, cornerRadius: CGFloat = 6) -> some View {
        modifier(HintGlow(isOn: isOn, cornerRadius: cornerRadius))
    }
}
