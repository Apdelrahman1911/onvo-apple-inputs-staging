import SwiftUI

/// The ONVO palette. Ink on lemon is the brand pair and is the same in both themes.
/// Everything else has a light and a dark value that match the web client's `palette.css`.
///
/// Lemon is for doing: solid actions, own chat bubbles, badges. On white, lemon text
/// or thin lemon icons have no contrast, so marks and links use `accent` instead.
enum OnvoColor {
    // MARK: Brand

    static let lemon = Color(hex: 0xC1FB55)
    static let ink = Color(hex: 0x060705)

    // MARK: Surfaces

    /// Page background.
    static let canvas = Color(light: 0xFFFFFF, dark: 0x000000)
    /// Cards and grouped rows on the canvas.
    static let card = Color(light: 0xF7F8F5, dark: 0x0F0F0F)
    /// Menus, popovers and cards that sit on a sheet.
    static let cardRaised = Color(light: 0xF5F6F2, dark: 0x1C1C1C)
    /// The same on glass with a game behind it. A little of the blur comes through.
    static let cardOnBlur = Color(light: Tone(0xF5F6F2, 0.66), dark: Tone(0x1C1C1C, 0.66))
    /// Sheets that are not glass.
    static let sheet = Color(light: 0xFFFFFF, dark: 0x131313)
    /// Fields, chips and secondary buttons. See-through in both themes, so that a button on a
    /// card stands out from it as much as one on the page.
    static let fill = Color(light: Tone(0x2A3415, 0.06), dark: Tone(0xFFFFFF, 0.08))
    /// A pressed or hovered neutral surface.
    static let fillPressed = Color(light: Tone(0x2A3415, 0.12), dark: Tone(0xFFFFFF, 0.14))
    /// A received chat bubble.
    static let bubble = Color(light: 0xF0F2EC, dark: 0x1C1C1C)
    /// One-pixel separators and card outlines.
    static let hairline = Color(light: Tone(0xE6E9E1), dark: Tone(0xFFFFFF, 0.10),
                                strongLight: Tone(0xB9BFB0), strongDark: Tone(0xFFFFFF, 0.32))

    // MARK: Text

    static let text = Color(light: 0x1B1E17, dark: 0xFFFFFF)
    static let textSecondary = Color(light: Tone(0x5C6356), dark: Tone(0xFFFFFF, 0.66),
                                     strongLight: Tone(0x40463B), strongDark: Tone(0xFFFFFF, 0.84))
    static let textTertiary = Color(light: Tone(0x656C5D), dark: Tone(0xFFFFFF, 0.50),
                                    strongLight: Tone(0x4A5145), strongDark: Tone(0xFFFFFF, 0.74))

    // MARK: Actions

    /// Fill of the primary action.
    static let action = lemon
    static let actionPressed = Color(light: 0xAFE941, dark: 0xCDFC77)
    /// Text and icons on `action`.
    static let onAction = Color(hex: 0x111609)
    /// Quiet text on `action`, such as the time in an own chat bubble.
    static let onActionSecondary = Color(hex: 0x111609, alpha: 0.68)
    /// Selected icons, links and the app tint.
    static let accent = Color(light: 0x1B1E17, dark: 0xC1FB55)
    /// Text on a solid `accent` or `text` surface.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x111609)
    /// Story rings, live marks and focus.
    static let ring = Color(light: 0x75A000, dark: 0xC1FB55)
    /// A very soft lemon wash behind notices and selected rows.
    static let accentSoft = Color(light: Tone(0xEDF7DA), dark: Tone(0xC1FB55, 0.12))

    // MARK: On a glow

    /// Buttons and rows on the blurred colors of a picture. They have no outline.
    static let glowFill = Color(light: Tone(0xFFFFFF, 0.55), dark: Tone(0xFFFFFF, 0.15))
    /// Gray text there. The gray of the page is too weak on colors.
    static let glowText = Color(light: Tone(0x1A1C16, 0.74), dark: Tone(0xFFFFFF, 0.76))

    /// The same buttons and rows on a plain card.
    static let plainFill = Color(light: Tone(0x2A3415, 0.08), dark: Tone(0xFFFFFF, 0.13))

    // MARK: Meaning

    /// The red of the system's menus, so that the app has one red. Darker on white, where small words need it.
    static let danger = Color(light: 0xD92B2F, dark: 0xFF4E4D)
    static let dangerSoft = Color(light: Tone(0xD92B2F, 0.08), dark: Tone(0xFF4E4D, 0.15))
    /// Behind white icons, such as in a swipe.
    static let dangerFill = Color(hex: 0xD92B2F)
    static let warning = Color(light: 0x8A5200, dark: 0xFFC25C)
    static let star = Color(light: 0xC75B04, dark: 0xFFAE42)
    static let heart = Color(light: 0xD81B56, dark: 0xFF5C7A)
    /// The three things people do with a post, everywhere the same: red, green and blue.
    static let repost = Color(light: 0x0B7A43, dark: 0x3DDC84)
    static let save = Color(light: 0x076ECA, dark: 0x5CB4FF)
    /// On covers, which are dark in both themes.
    static let saveOnArt = Color(hex: 0x5CB4FF)
    static let success = Color(light: 0x3E7A00, dark: 0xC1FB55)

    /// Light behind the pictures of Build.
    static let brandGlow = lemon.opacity(0.22)
    static let verified = Color(light: 0x076ECA, dark: 0x79BEFF)
}

/// Shading that keeps text readable over game art and photos, in any theme.
enum OnvoGradient {
    /// Under a title at the bottom edge of a cover.
    static let artBottom = LinearGradient(
        stops: [
            .init(color: .black.opacity(0), location: 0),
            .init(color: .black.opacity(0.18), location: 0.35),
            .init(color: .black.opacity(0.78), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)
    /// Under the status bar and glass buttons at the top edge of a cover.
    static let artTop = LinearGradient(
        stops: [
            .init(color: .black.opacity(0.46), location: 0),
            .init(color: .black.opacity(0), location: 1),
        ],
        startPoint: .top, endPoint: .bottom)
    /// Under the bar of a page whose art runs up to the top edge. In the color of the page,
    /// because the clock is dark in light, and only as strong as the clock needs.
    static let artUnderBar = LinearGradient(
        colors: [Color(light: Tone(0xFFFFFF, 0.6), dark: Tone(0x000000, 0.44)),
                 Color(light: Tone(0xFFFFFF, 0), dark: Tone(0x000000, 0))],
        startPoint: .top, endPoint: .bottom)
    /// Fades art into the page below it.
    static let artToCanvas = LinearGradient(
        stops: [
            .init(color: OnvoColor.canvas.opacity(0), location: 0),
            .init(color: OnvoColor.canvas.opacity(0.72), location: 0.72),
            .init(color: OnvoColor.canvas, location: 1),
        ],
        startPoint: .top, endPoint: .bottom)
}

/// One theme's value of a color: a 24-bit hex and how much of it shows.
struct Tone {
    let hex: UInt32
    let alpha: Double

    init(_ hex: UInt32, _ alpha: Double = 1) {
        self.hex = hex
        self.alpha = alpha
    }

    var uiColor: UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: CGFloat(alpha))
    }
}

extension Color {
    /// Build a color from a 24-bit RGB hex, such as `0xC1FB55`.
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// An opaque color that resolves differently in light and dark.
    init(light: UInt32, dark: UInt32) {
        self.init(light: Tone(light), dark: Tone(dark))
    }

    /// The strong tones replace the regular ones when Increase Contrast is on.
    init(light: Tone, dark: Tone, strongLight: Tone? = nil, strongDark: Tone? = nil) {
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let isStrong = traits.accessibilityContrast == .high
            let regular = isDark ? dark : light
            let strong = isDark ? strongDark : strongLight
            return (isStrong ? strong ?? regular : regular).uiColor
        })
    }
}

extension EnvironmentValues {
    /// The view stands on the blurred colors of a picture and not on the plain app.
    @Entry var isOnGlow = false
}
