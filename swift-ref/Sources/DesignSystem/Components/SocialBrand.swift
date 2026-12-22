import SwiftUI

/// Real social-platform glyphs (imported from the web's icon set —
/// `social_<code>` template assets) plus each platform's brand colour. Shared by
/// the profile bio links and the share sheet so both show the actual logos.
enum SocialBrand {
    /// Tintable template asset name for a `LinkType` (e.g. `.ig` → `social_ig`).
    static func asset(_ type: LinkType) -> String { "social_\(type.rawValue)" }

    /// Glyph colour when rendered WITHOUT a coloured circle (profile bio): brand
    /// colour for colourful platforms, adaptive `.primary` for black-brand ones,
    /// and a dimmed GitHub.
    static func glyphColor(_ type: LinkType) -> Color {
        switch type {
        case .tw, .tk: .primary
        case .gh: Color.primary.opacity(0.55)
        default: color(type)
        }
    }

    static func color(_ type: LinkType) -> Color {
        switch type {
        case .ig: Color(red: 0.76, green: 0.20, blue: 0.55)
        case .tw: .black
        case .tk: .black
        case .yt: Color(red: 0.90, green: 0.13, blue: 0.13)
        case .sp: Color(red: 0.11, green: 0.73, blue: 0.33)
        case .gh: Color(.darkGray)
        case .ln: Color(red: 0.05, green: 0.47, blue: 0.71)
        case .fb: Color(red: 0.09, green: 0.47, blue: 0.95)
        case .sc: Color(red: 1.0, green: 0.34, blue: 0.13)
        case .pt: Color(red: 0.90, green: 0.07, blue: 0.22)
        case .sn: Color(red: 0.98, green: 0.84, blue: 0.0)
        case .rd: Color(red: 1.0, green: 0.27, blue: 0.0)
        case .wa: Color(red: 0.15, green: 0.83, blue: 0.45)
        case .bh: Color(red: 0.0, green: 0.33, blue: 1.0)
        case .an: Color(red: 0.55, green: 0.20, blue: 0.85)
        case .gm: .gray
        }
    }
}
