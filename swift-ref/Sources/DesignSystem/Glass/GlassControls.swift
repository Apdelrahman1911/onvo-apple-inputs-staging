import SwiftUI

/// A capsule button rendered in Liquid Glass with a subtle press response.
/// Use `.buttonStyle(.glass)` / `.glassProminent` (brand-tinted) at call sites.
struct GlassButtonStyle: ButtonStyle {
    var variant: GlassVariant = .regular
    var paddingH: CGFloat = 18
    var paddingV: CGFloat = 11

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .padding(.horizontal, paddingH)
            .padding(.vertical, paddingV)
            .glass(variant, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == GlassButtonStyle {
    /// Regular Liquid Glass capsule.
    static var glass: GlassButtonStyle { GlassButtonStyle() }
    /// Brand-tinted Liquid Glass capsule for the primary action.
    static var glassProminent: GlassButtonStyle { GlassButtonStyle(variant: .tinted(OnvoColor.brand)) }
}

/// Icon-only round glass button (header chrome). Tapping animates a soft press.
struct GlassIconButton: View {
    let systemName: String
    var diameter: CGFloat = 38
    var variant: GlassVariant = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .glassCircle(variant, diameter: diameter)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// Generic press-shrink style used by icon chrome.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// Groups multiple glass shapes so they blend/morph together. Maps to
/// `GlassEffectContainer` on iOS 26; a plain passthrough otherwise.
struct GlassContainer<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}
