import SwiftUI

/// The Liquid Glass design layer.
///
/// onvo targets Apple's Liquid Glass look. The genuine APIs (`glassEffect`,
/// `GlassEffectContainer`, `.buttonStyle(.glass)`) ship only in the **iOS 26 SDK
/// (Xcode 26 / Swift 6.2)**. GlassKit gates those calls behind
/// `#if compiler(>=6.2)` + `if #available(iOS 26)`, so:
///
/// * Built with **Xcode 26** → real, system Liquid Glass (free of charge).
/// * Built with **Xcode 16/17** → a high-fidelity `.ultraThinMaterial` capsule
///   with a specular highlight + hairline stroke + soft shadow that ships today.
///
/// Every glass surface in the app (header buttons, the floating compose button,
/// the tab bar, sheet chrome) routes through this one file, so adopting the real
/// API later is a single-file change with zero call-site churn.

/// Visual variant of a glass surface.
enum GlassVariant: Equatable {
    /// Frosted, adapts to content behind it — the default for chrome.
    case regular
    /// More transparent — for media overlays (story controls, etc.).
    case clear
    /// Brand- or accent-tinted glass for prominent actions.
    case tinted(Color)

    var tint: Color? {
        if case .tinted(let c) = self { return c }
        return nil
    }
}

extension View {
    /// Apply a Liquid Glass background clipped to `shape`.
    @ViewBuilder
    func glass(_ variant: GlassVariant = .regular, in shape: some InsettableShape = Capsule()) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.modifier(SystemGlass(variant: variant, shape: shape))
        } else {
            self.modifier(MaterialGlass(variant: variant, shape: shape))
        }
        #else
        self.modifier(MaterialGlass(variant: variant, shape: shape))
        #endif
    }

    /// Convenience for circular icon chrome (header buttons).
    func glassCircle(_ variant: GlassVariant = .regular, diameter: CGFloat = 38) -> some View {
        self.frame(width: diameter, height: diameter)
            .glass(variant, in: Circle())
    }
}

// MARK: - Fallback (Xcode 16/17): material approximation

private struct MaterialGlass<S: InsettableShape>: ViewModifier {
    let variant: GlassVariant
    let shape: S
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint = variant.tint {
                        shape.fill(tint.opacity(scheme == .dark ? 0.30 : 0.22))
                    }
                    // Specular highlight: a soft top-leading sheen.
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(scheme == .dark ? 0.18 : 0.55),
                                     Color.white.opacity(0.0)],
                            startPoint: .topLeading, endPoint: .center
                        )
                    )
                    .blendMode(.plusLighter)
                    .opacity(variant == .clear ? 0.4 : 1)
                }
            }
            .overlay {
                // Hairline rim that catches light, like the glass edge.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(scheme == .dark ? 0.35 : 0.7),
                                 Color.white.opacity(0.05)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.12), radius: 14, y: 6)
    }
}

// MARK: - Real Liquid Glass (Xcode 26 / iOS 26)

#if compiler(>=6.2)
@available(iOS 26.0, *)
private struct SystemGlass<S: Shape>: ViewModifier {
    let variant: GlassVariant
    let shape: S

    func body(content: Content) -> some View {
        switch variant {
        case .regular:
            content.glassEffect(.regular, in: shape)
        case .clear:
            content.glassEffect(.clear, in: shape)
        case .tinted(let color):
            content.glassEffect(.regular.tint(color), in: shape)
        }
    }
}
#endif
