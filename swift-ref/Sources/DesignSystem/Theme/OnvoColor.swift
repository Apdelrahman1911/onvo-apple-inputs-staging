import SwiftUI

/// Brand palette. Neutrals deliberately use the native semantic colors
/// (`Color.primary`, `.secondary`, `Color(.systemBackground)`, …) so the app
/// feels like iOS rather than a recoloured web page; only the onvo violet and
/// its gradient are brand-specific. Brand violet ≈ web `--color-primary`
/// (oklch 0.55 0.23 293) / email gradient `#6D3DF5 → #4D2AA8`.
enum OnvoColor {
    /// The onvo brand violet — used as the app-wide `.tint`. Slightly lighter in
    /// dark mode for contrast, mirroring the web token bump.
    static let brand = Color(light: 0x6D3DF5, dark: 0x8B6CFF)

    /// Fixed brand gradient (theme-independent), for hero/auth/Plus surfaces.
    static let brandGradientStart = Color(hex: 0x6D3DF5)
    static let brandGradientEnd = Color(hex: 0x4D2AA8)
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [brandGradientStart, brandGradientEnd],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Soft brand glow used behind hero art / Plus paywall.
    static let brandGlow = Color(hex: 0x8B6CFF).opacity(0.35)

    /// Destructive / verified accents lean on system colors.
    static let destructive = Color.red
    static let verified = brand
    static let likeActive = Color(hex: 0xF43F5E) // rose-500, matches web heart fill
    static let repostActive = Color(hex: 0xFB923C) // amber/orange-400, warm light orange

    /// The shared card surface for posts, inbox rows, and notification rows — the
    /// single source of truth so the three stay in sync. Light mode keeps the
    /// solid grouped surface; dark mode drops the opacity a touch so cards settle
    /// into the page instead of sitting as a stark light slab over the near-black
    /// background. Composited over `systemGroupedBackground` (the feed/list bg).
    static func cardFill(_ scheme: ColorScheme) -> Color {
        let base = Color(.secondarySystemGroupedBackground)
        return scheme == .dark ? base.opacity(0.55) : base
    }
}

extension Color {
    /// Build a color from a 24-bit RGB hex (e.g. `0x6D3DF5`).
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// A dynamic color that resolves differently in light vs dark.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
