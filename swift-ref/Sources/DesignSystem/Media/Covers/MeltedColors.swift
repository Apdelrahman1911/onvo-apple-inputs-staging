import CoreImage
import UIKit

/// The blurred colors of a cover, fading in from nothing and getting darker, as one tiny picture that is stretched
/// over the art. It is drawn once: a live blur would run again for every card in every frame of a scroll.
enum MeltedColors {
    struct Request: Hashable, Sendable {
        let url: URL
        /// Of the card, because the colors have to lie on the art they come from.
        let aspect: CGFloat
        /// Where the art starts to melt, from the top.
        let start: CGFloat
    }

    /// For the lower end of the art, where the words stand.
    static let shade: CGFloat = 0.52

    private static let width: CGFloat = 64
    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 200
        return cache
    }()

    static func known(_ request: Request) -> UIImage? { cache.object(forKey: key(request)) }

    static func make(_ request: Request) async -> UIImage? {
        if let known = known(request) { return known }
        // The blur hides all detail, so a thumbnail is enough.
        guard let target = ImageTarget(size: CGSize(width: 120, height: 120), scale: 1),
              let art = try? await ImagePipeline.shared.image(for: ImageRequest(url: request.url, target: target)).image,
              !Task.isCancelled else { return nil }
        let picture = await Task.detached(priority: .userInitiated) { draw(art.images?.first ?? art, request) }.value
        if let picture { cache.setObject(picture, forKey: key(request)) }
        return picture
    }

    /// Draws the colors of covers that are likely to come next, one after the other and behind everything else.
    static func prepare(_ covers: [String?], aspect: CGFloat, start: CGFloat) async {
        for cover in covers {
            guard !Task.isCancelled, let url = MediaURL.resolve(cover) else { continue }
            _ = await make(Request(url: url, aspect: aspect, start: start))
        }
    }

    private static func key(_ request: Request) -> NSString {
        "\(request.url.absoluteString)|\(request.aspect)|\(request.start)" as NSString
    }

    private static func draw(_ art: UIImage, _ request: Request) -> UIImage? {
        let size = CGSize(width: width, height: (width / request.aspect).rounded())
        guard let blurred = blurred(art, size: size) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let page = renderer.cgContext
            UIImage(cgImage: blurred).draw(in: CGRect(origin: .zero, size: size))
            page.setBlendMode(.destinationIn)
            fade(page, size, from: request.start, to: min(request.start + 0.34, 1), alpha: 1)
            page.setBlendMode(.normal)
            fade(page, size, from: request.start, to: 1, alpha: shade)
        }
    }

    private static func blurred(_ art: UIImage, size: CGSize) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let scale = max(size.width / art.size.width, size.height / art.size.height)
        let filled = CGSize(width: art.size.width * scale, height: art.size.height * scale)
        let place = CGRect(x: (size.width - filled.width) / 2, y: (size.height - filled.height) / 2, width: filled.width, height: filled.height)
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in art.draw(in: place) }
        guard let input = CIImage(image: small) else { return nil }
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: width / 7)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35])
        return context.createCGImage(output, from: input.extent)
    }

    /// Black from nothing to `alpha`, from one height to another.
    private static func fade(_ page: CGContext, _ size: CGSize, from start: CGFloat, to end: CGFloat, alpha: CGFloat) {
        let colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(alpha).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) else { return }
        page.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height * start), end: CGPoint(x: 0, y: size.height * end),
                                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}
