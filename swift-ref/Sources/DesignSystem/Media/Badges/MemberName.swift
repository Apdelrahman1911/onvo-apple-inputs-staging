import SwiftUI

/// A name with its seals. A long name ends in "…", at accessibility sizes after two lines;
/// the seals always stay whole, next to the last word.
///
///     MemberName(author.name, badges: author.badgeMarks)
///     MemberName(profile.name, badges: profile.badgeMarks, style: .title, wraps: true)
struct MemberName: View {
    private let name: String
    private let badges: [BadgeMark]
    private let style: OnvoTextStyle
    private let weight: OnvoFont.Weight?
    private let wraps: Bool
    @ScaledMetric private var sealSize: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The logo of a business is a picture from the server. In a text it can only stand once it is there.
    @State private var logo: UIImage?

    /// - Parameter wraps: lets a long name take several lines, for headings.
    init(_ name: String, badges: [BadgeMark] = [], style: OnvoTextStyle = .headline,
         weight: OnvoFont.Weight? = nil, wraps: Bool = false) {
        self.name = name
        self.badges = badges
        self.style = style
        self.weight = weight
        self.wraps = wraps
        _sealSize = ScaledMetric(wrappedValue: Self.sealSize(for: style), relativeTo: style.relativeTo)
    }

    var body: some View {
        Group {
            if wraps, !badges.isEmpty {
                wrappingName
            } else {
                HStack(spacing: sealSize * 0.22) {
                    Text(verbatim: name)
                        .onvoFont(style, weight: weight)
                        .lineLimit(wraps ? nil : typeSize.isAccessibilitySize ? 2 : 1)
                        .truncationMode(.tail)
                        // In a place of exactly its own width, a rounded part of a point would cost two letters.
                        .allowsTightening(true)
                    if !badges.isEmpty {
                        HStack(spacing: 2) {
                            ForEach(badges, id: \.self) { BadgeSeal($0, size: sealSize) }
                        }
                        .fixedSize()
                        .layoutPriority(1)
                    }
                }
            }
        }
        .task(id: business) { logo = wraps ? await BadgeImage.logo(business, size: sealSize, scale: displayScale) : nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([name] + badges.map(\.title)).joined(separator: ", "))
        .accessibilityAddTraits(.isStaticText)
    }

    /// The seals are part of the text here, so they wrap together with the last word.
    private var wrappingName: some View {
        // The marks around the name keep its own direction; the space does not break.
        let text = Text(verbatim: "\u{2068}\(name)\u{2069}\u{00A0}")
        // A narrow space that does not break keeps several seals apart, and on one line.
        return badges.enumerated().reduce(text) { text, badge in
            (badge.offset == 0 ? text : text + Text(verbatim: "\u{202F}")) + inlineSeal(badge.element)
        }
            .onvoFont(style, weight: weight)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var business: Affiliation? { badges.compactMap(\.business).first }

    private func inlineSeal(_ mark: BadgeMark) -> Text {
        mark.inline(size: sealSize, text: sealSize * style.size / Self.sealSize(for: style), logo: logo, scheme: colorScheme, scale: displayScale)
    }

    /// Clearly larger than the letters, as large in a heading as in a row, so that its picture can be seen.
    static func sealSize(for style: OnvoTextStyle) -> CGFloat {
        (style.size * (style.size < 20 ? 1.2 : 1.1)).rounded()
    }
}

extension BadgeMark {
    /// The seal as a part of a text whose letters have the size `text`.
    @MainActor
    func inline(size: CGFloat, text: CGFloat, logo: UIImage?, scheme: ColorScheme, scale: CGFloat) -> Text {
        guard let image = business == nil ? BadgeImage.image(artwork, size: size, scheme: scheme, scale: scale) : logo else { return Text(verbatim: "") }
        // In the middle of the capital letters, which are 0.7 of the size of the text.
        return Text(Image(uiImage: image)).baselineOffset((text * 0.7 - size) / 2)
    }
}

/// Seals as pictures, because only a picture can stand inside a text.
@MainActor
enum BadgeImage {
    private struct Key: Hashable {
        let art: BadgeArtwork
        let size: CGFloat
        let scheme: ColorScheme
        let scale: CGFloat
    }

    private static var drawn: [Key: UIImage] = [:]

    /// The logo of a business in its square shape.
    static func logo(_ business: Affiliation?, size: CGFloat, scale: CGFloat) async -> UIImage? {
        guard let url = MediaURL.resolve(business?.avatarUrl), let target = ImageTarget(size: CGSize(width: size, height: size), scale: scale),
              let picture = try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target)).image else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let box = CGRect(x: 0, y: 0, width: size, height: size)
        return UIGraphicsImageRenderer(size: box.size, format: format).image { _ in
            UIBezierPath(roundedRect: box, cornerRadius: size * 0.26).addClip()
            let fill = max(size / picture.size.width, size / picture.size.height)
            let fitted = CGSize(width: picture.size.width * fill, height: picture.size.height * fill)
            picture.draw(in: CGRect(x: (size - fitted.width) / 2, y: (size - fitted.height) / 2, width: fitted.width, height: fitted.height))
        }
    }

    static func image(_ art: BadgeArtwork, size: CGFloat, scheme: ColorScheme, scale: CGFloat) -> UIImage {
        let key = Key(art: art, size: size, scheme: scheme, scale: scale)
        if let image = drawn[key] { return image }
        let renderer = ImageRenderer(content: BadgeSeal(art, size: size).environment(\.colorScheme, scheme))
        renderer.scale = scale
        let image = renderer.uiImage ?? UIImage()
        drawn[key] = image
        return image
    }
}
