import SwiftUI

/// The logos and colors of other platforms, for profile links and the share sheet.
enum SocialBrand {
    /// Name of the logo in the asset catalog. It takes the foreground color.
    static func asset(_ type: LinkType) -> String { "social_\(type.rawValue)" }

    /// The color of a logo that stands on the page itself. Brands that are black, or too
    /// pale or dark for one of the themes, take the text color.
    static func glyphColor(_ type: LinkType) -> Color {
        switch type {
        case .tw, .tk, .gh, .sn, .gm: OnvoColor.text
        default: color(type)
        }
    }

    /// The color of a disc with a white logo on it.
    static func color(_ type: LinkType) -> Color {
        switch type {
        case .ig: Color(hex: 0xC2338C)
        case .tw, .tk: .black
        case .yt: Color(hex: 0xE62121)
        case .sp: Color(hex: 0x1CBA54)
        case .gh: Color(hex: 0x24292F)
        case .ln: Color(hex: 0x0D78B5)
        case .fb: Color(hex: 0x1778F2)
        case .sc: Color(hex: 0xFF5721)
        case .pt: Color(hex: 0xE61238)
        case .sn: Color(hex: 0xFAD600)
        case .rd: Color(hex: 0xFF4500)
        case .wa: Color(hex: 0x26D473)
        case .bh: Color(hex: 0x0054FF)
        case .an: Color(hex: 0x8C33D9)
        case .gm: .gray
        }
    }
}

/// The logo of a platform.
///
///     SocialMark(.ig, size: 20)            // in the current color
///     SocialMark(.ig, size: 44, onDisc: true)
struct SocialMark: View {
    private let type: LinkType
    private let size: CGFloat
    private let onDisc: Bool

    init(_ type: LinkType, size: CGFloat = 20, onDisc: Bool = false) {
        self.type = type
        self.size = size
        self.onDisc = onDisc
    }

    var body: some View {
        if onDisc {
            logo(size * 0.5)
                // Snapchat's logo is black on yellow.
                .foregroundStyle(type == .sn ? Color.black : .white)
                .frame(width: size, height: size)
                .background(SocialBrand.color(type), in: Circle())
                .overlay(Circle().strokeBorder(OnvoColor.artEdge, lineWidth: 0.5))
        } else {
            logo(size)
        }
    }

    private func logo(_ size: CGFloat) -> some View {
        Image(SocialBrand.asset(type))
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
