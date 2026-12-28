import SwiftUI

enum CoverRatio {
    /// Cards, grids and lists of games.
    case wide
    /// The featured hero.
    case hero
    /// Rows.
    case square

    var value: CGFloat {
        switch self {
        case .wide: 16 / 9
        case .hero: 4 / 5
        case .square: 1
        }
    }
}

enum CoverFit {
    /// Fills the shape and cuts what does not fit.
    case fill
    /// Shows all of the art, with a blurred copy behind it. For art of another shape.
    case blurredEdges
}

/// Game art in one of the three cover shapes, with the faint edge that every cover has.
///
///     CoverImage(game.cover, title: game.title)
///     CoverImage(game.cover, title: game.title, ratio: .hero, radius: OnvoRadius.xxl, fit: .blurredEdges) {
///         LiveMark().padding(10)
///     }
///
/// It takes the width it is given and derives its height. Without art it shows the first
/// letter of the title on a dark tone that belongs to that title.
struct CoverImage<Overlay: View>: View {
    private let address: String?
    private let title: String
    private let ratio: CoverRatio
    private let radius: CGFloat
    private let fit: CoverFit
    private let alignment: Alignment
    private let overlay: Overlay

    /// - Parameters:
    ///   - title: the name of the game, for the placeholder.
    ///   - overlay: progress, a live mark or a badge on top of the art, inside its corners.
    init(_ address: String?, title: String = "", ratio: CoverRatio = .wide, radius: CGFloat = OnvoRadius.xl,
         fit: CoverFit = .fill, alignment: Alignment = .bottomLeading, @ViewBuilder overlay: () -> Overlay) {
        self.address = address
        self.title = title
        self.ratio = ratio
        self.radius = radius
        self.fit = fit
        self.alignment = alignment
        self.overlay = overlay()
    }

    var body: some View {
        Color.clear
            .aspectRatio(ratio.value, contentMode: .fit)
            .overlay { art }
            .overlay(alignment: alignment) { overlay }
            .onvoCorners(radius)
            .artEdge(radius)
            .contentShape(RoundedRectangle.onvo(radius))
    }

    @ViewBuilder
    private var art: some View {
        switch fit {
        case .fill:
            RemoteImage(address) { CoverPlaceholder(title: title, showsInitial: $0 == .missing) }
        case .blurredEdges:
            ZStack {
                CoverBackdrop(address, title: title)
                RemoteImage(address, contentMode: .fit) { CoverPlaceholder(title: title, showsInitial: $0 == .missing) }
            }
        }
    }
}

extension CoverImage where Overlay == EmptyView {
    init(_ address: String?, title: String = "", ratio: CoverRatio = .wide, radius: CGFloat = OnvoRadius.xl, fit: CoverFit = .fill) {
        self.init(address, title: title, ratio: ratio, radius: radius, fit: fit) { EmptyView() }
    }
}

/// A soft, dark copy of a cover to put behind it: the player's loading screen, a page
/// header, art that does not fill its frame. Fills the space it is given.
struct CoverBackdrop: View {
    private let address: String?
    private let title: String
    private let blur: CGFloat

    init(_ address: String?, title: String = "", blur: CGFloat = 28) {
        self.address = address
        self.title = title
        self.blur = blur
    }

    var body: some View {
        // The blur hides all detail, so a thumbnail is enough.
        RemoteImage(address, targetSize: CGSize(width: 96, height: 96)) { _ in
            CoverPlaceholder(title: title, showsInitial: false)
        }
        .blur(radius: blur, opaque: true)
        .saturation(1.4)
        // Hides the edges, where the blur runs out of picture.
        .scaleEffect(1.15)
        .overlay(Color.black.opacity(0.32))
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What a cover looks like without art. It is dark in both themes, like most game art.
struct CoverPlaceholder: View {
    let title: String
    var showsInitial = true

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, light = Color(hex: CoverTone.light(for: title))
            Color(hex: CoverTone.hex(for: title))
                // Two soft lights, or a large cover without art is a flat, dead area.
                .overlay {
                    RadialGradient(colors: [light.opacity(0.9), light.opacity(0)], center: .topLeading,
                                   startRadius: 0, endRadius: max(size.width, size.height) * 0.95)
                }
                .overlay {
                    RadialGradient(colors: [light.opacity(0.45), light.opacity(0)], center: .bottomTrailing,
                                   startRadius: 0, endRadius: max(size.width, size.height) * 0.6)
                }
                .overlay {
                    if showsInitial, let initial = CoverTone.initial(of: title) {
                        Text(verbatim: initial)
                            .onvoInitialFont(initial, size: min(size.width, size.height) * 0.42)
                            .foregroundStyle(.white.opacity(0.94))
                    }
                }
        }
        .accessibilityHidden(true)
    }
}
