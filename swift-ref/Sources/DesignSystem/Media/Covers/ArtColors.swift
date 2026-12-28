import SwiftUI

/// A picture blurred until only its colors are left. What stands on it uses `isOnGlow`.
/// Reduce Transparency replaces it with the plain shade of a card.
struct ArtColors: View {
    private let address: String?
    private let image: UIImage?
    private let title: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var isPlain

    /// - Parameters:
    ///   - image: a picture that is not uploaded yet.
    ///   - title: the name of a game, whose own colors stand in for missing art.
    init(address: String?, image: UIImage? = nil, title: String? = nil) {
        self.address = address
        self.image = image
        self.title = title
    }

    var body: some View {
        Group {
            if isPlain { OnvoColor.card } else { colors }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var colors: some View {
        Group {
            if let image {
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
            } else {
                // The blur hides all detail, so a thumbnail is enough.
                RemoteImage(address, targetSize: CGSize(width: 96, height: 96)) { _ in
                    if let title { CoverPlaceholder(title: title, showsInitial: false) } else { Color.clear }
                }
            }
        }
        .blur(radius: 50, opaque: true)
        .saturation(1.6)
        // Hides the edges, where the blur runs out of picture.
        .scaleEffect(1.25)
        // Bright art must leave the text on it readable.
        .overlay { scheme == .dark ? Color.black.opacity(0.5) : Color.white.opacity(0.56) }
        .clipped()
    }
}

/// The page sliding over the colors of a picture.
enum PageEdge {
    /// How round the page is there, and how far the colors reach below its edge.
    static let radius: CGFloat = 34

    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
    }
}

extension View {
    /// Puts a header on the blurred colors of its art. The page that follows covers their end with `pageOverArt`.
    func onArtColors(_ address: String?, title: String) -> some View { modifier(ArtHeader(address: address, title: title)) }

    func pageOverArt(_ surface: Color = OnvoColor.canvas) -> some View { background(surface, in: PageEdge.shape) }
}

private struct ArtHeader: ViewModifier {
    let address: String?
    let title: String
    @Environment(\.accessibilityReduceTransparency) private var isPlain

    func body(content: Content) -> some View {
        content
            .environment(\.isOnGlow, !isPlain)
            .background {
                ArtColors(address: address, title: title)
                    .padding(.bottom, -PageEdge.radius)
                    .fillsPull()
            }
    }
}
