import SwiftUI

/// Why there is no picture to show.
enum ImageAbsence { case loading, missing }

/// A picture from the network that fills the space it is given.
///
///     RemoteImage(story.imageUrl)
///         .frame(width: 72, height: 96)
///         .onvoCorners(OnvoRadius.lg)
///
/// It is decoration for VoiceOver. Where the picture is the content, add
/// `.accessibilityElement().accessibilityLabel(…)`.
struct RemoteImage<Placeholder: View>: View {
    private let url: URL?
    private let contentMode: ContentMode
    private let targetSize: CGSize?
    private let placeholder: (ImageAbsence) -> Placeholder

    /// - Parameters:
    ///   - address: as it came from the API: absolute, or relative to the web origin.
    ///   - targetSize: the size in points to decode for. Leave it out to use the size the
    ///     view gets; pass it when that size changes all the time, as in a stretching header.
    ///   - placeholder: what stands in while the picture loads, and when there is none.
    init(_ address: String?, contentMode: ContentMode = .fill, targetSize: CGSize? = nil,
         @ViewBuilder placeholder: @escaping (ImageAbsence) -> Placeholder) {
        self.init(url: MediaURL.resolve(address), contentMode: contentMode, targetSize: targetSize, placeholder: placeholder)
    }

    init(url: URL?, contentMode: ContentMode = .fill, targetSize: CGSize? = nil,
         @ViewBuilder placeholder: @escaping (ImageAbsence) -> Placeholder) {
        self.url = url
        self.contentMode = contentMode
        self.targetSize = targetSize
        self.placeholder = placeholder
    }

    var body: some View {
        Color.clear
            .overlay {
                if let targetSize {
                    picture(for: targetSize)
                } else {
                    GeometryReader { geometry in
                        picture(for: geometry.size)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
            }
            .clipped()
            // The overflow of a filled picture must not catch touches next to the view.
            .contentShape(Rectangle())
    }

    private func picture(for size: CGSize) -> some View {
        SizedImage(url: url, contentMode: contentMode, size: size, placeholder: placeholder)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension RemoteImage where Placeholder == NeutralPlaceholder {
    init(_ address: String?, contentMode: ContentMode = .fill, targetSize: CGSize? = nil) {
        self.init(address, contentMode: contentMode, targetSize: targetSize) { _ in NeutralPlaceholder() }
    }

    init(url: URL?, contentMode: ContentMode = .fill, targetSize: CGSize? = nil) {
        self.init(url: url, contentMode: contentMode, targetSize: targetSize) { _ in NeutralPlaceholder() }
    }
}

struct NeutralPlaceholder: View {
    var body: some View { Rectangle().fill(OnvoColor.fill) }
}

private struct SizedImage<Placeholder: View>: View {
    let url: URL?
    let contentMode: ContentMode
    let size: CGSize
    let placeholder: (ImageAbsence) -> Placeholder
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ImageLoading(url: url, target: ImageTarget(size: size, scale: displayScale, mode: contentMode == .fill ? .fill : .fit)) { phase in
            switch phase {
            case .loaded(let image): LoadedImage(image, contentMode: contentMode).transition(.opacity)
            case .loading: placeholder(.loading).transition(.opacity)
            case .missing: placeholder(.missing).transition(.opacity)
            }
        }
    }
}

/// A decoded picture, moving if it is animated and the reader allows it.
struct LoadedImage: View {
    private let image: UIImage
    private let contentMode: ContentMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityPlayAnimatedImages) private var playsAnimatedImages

    init(_ image: UIImage, contentMode: ContentMode = .fill) {
        self.image = image
        self.contentMode = contentMode
    }

    var body: some View {
        if let frames = image.images, frames.count > 1, playsAnimatedImages, !reduceMotion {
            AnimatedImageView(image: image, contentMode: contentMode)
        } else {
            Image(uiImage: image.images?.first ?? image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
                .accessibilityIgnoresInvertColors()
        }
    }
}

/// SwiftUI draws only the first frame of an animated `UIImage`.
private struct AnimatedImageView: UIViewRepresentable {
    let image: UIImage
    let contentMode: ContentMode

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.clipsToBounds = true
        view.accessibilityIgnoresInvertColors = true
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.contentMode = contentMode == .fill ? .scaleAspectFill : .scaleAspectFit
        // Setting the same image again would start the animation over.
        if view.image !== image { view.image = image }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIImageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: image.size)
    }
}
