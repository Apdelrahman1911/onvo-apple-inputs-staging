import SwiftUI

/// Corner radii + spacing tokens, mirroring the web's soft-radius scale
/// (`--radius-* ≈ 8 / 11 / 14 / 18 / 22pt`).
enum OnvoRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 11
    static let lg: CGFloat = 14
    static let xl: CGFloat = 18
    static let xxl: CGFloat = 22
    static let pill: CGFloat = 999
}

enum OnvoSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

extension Font {
    /// Headline-ish title used on screen headers.
    static let onvoTitle = Font.system(.title2, design: .rounded).weight(.bold)
    static let onvoHeadline = Font.system(.headline, design: .rounded)
}
