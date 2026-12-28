import SwiftUI

/// The Liquid Glass layer. Every glass surface in the app goes through this file.
///
/// iOS 26 draws the system material. Older systems get a material with a lit rim that
/// reads the same at a glance. The iOS 26 calls need the Swift 6.2 compiler (Xcode 26),
/// so they are also behind a compiler check.
///
/// Glass is for things that float over content: bars, floating buttons, controls over
/// art and in a game. Cards and rows are solid. Glass never sits on glass.
enum GlassVariant: Equatable {
    /// Adapts to what is behind it. The default for bars and buttons.
    case regular
    /// More transparent, for controls over art or a game. Shade the art underneath.
    case clear
    /// Colored glass that still shows its background.
    case tinted(Color)
    /// The one floating primary action: lemon with ink on top.
    case action
}

extension View {
    /// Puts the view on glass clipped to `shape`. Interactive glass reacts to touch on iOS 26.
    @ViewBuilder
    func glass(_ variant: GlassVariant = .regular, in shape: some InsettableShape = Capsule(),
               interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            modifier(SystemGlass(variant: variant, shape: shape, interactive: interactive))
        } else {
            modifier(MaterialGlass(variant: variant, shape: shape))
        }
        #else
        modifier(MaterialGlass(variant: variant, shape: shape))
        #endif
    }

    func glassCircle(_ variant: GlassVariant = .regular, diameter: CGFloat = 44, interactive: Bool = false) -> some View {
        frame(width: diameter, height: diameter)
            .glass(variant, in: Circle(), interactive: interactive)
    }
}

/// Neighbouring glass shapes share one container, so they blend and are drawn in one pass.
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

// MARK: - Before iOS 26

private struct MaterialGlass<S: InsettableShape>: ViewModifier {
    let variant: GlassVariant
    let shape: S
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background {
                if variant == .action {
                    shape.fill(OnvoColor.action)
                } else if reduceTransparency {
                    shape.fill(OnvoColor.cardRaised)
                    shape.fill(tint)
                } else {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(tint)
                    shape.fill(sheen).blendMode(.plusLighter)
                }
            }
            .overlay { shape.strokeBorder(rim, lineWidth: 0.75).allowsHitTesting(false) }
            .clipShape(shape)
            .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.10), radius: 16, y: 6)
    }

    private var tint: Color {
        switch variant {
        case .tinted(let color): color.opacity(scheme == .dark ? 0.30 : 0.22)
        case .clear: .black.opacity(0.12)
        case .regular, .action: .clear
        }
    }

    private var sheen: LinearGradient {
        let strength = scheme == .dark ? 0.10 : 0.45
        return LinearGradient(colors: [.white.opacity(variant == .clear ? strength / 2 : strength), .white.opacity(0)],
                              startPoint: .topLeading, endPoint: .center)
    }

    private var rim: LinearGradient {
        LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.28 : 0.75), .white.opacity(0.06)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - iOS 26

#if compiler(>=6.2)
@available(iOS 26.0, *)
private struct SystemGlass<S: Shape>: ViewModifier {
    let variant: GlassVariant
    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        content.glassEffect(glass.interactive(interactive), in: shape)
    }

    private var glass: Glass {
        switch variant {
        case .regular: .regular
        case .clear: .clear
        case .tinted(let color): .regular.tint(color)
        case .action: .regular.tint(OnvoColor.action)
        }
    }
}
#endif
