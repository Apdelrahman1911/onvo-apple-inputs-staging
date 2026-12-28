import CoreImage
import UIKit

/// Everything a finished story is drawn from. It crosses to another thread, where no view is.
struct StoryScene: Sendable {
    enum Back: Sendable {
        /// - part: what is in the frame, in shares of the photo. Nil is its middle.
        /// - fits: the whole photo over its own blurred copy, whatever the frame says.
        case photo(Data, part: CGRect?, fits: Bool)
        case background(StoryBackground)
    }

    let back: Back
    var art = StoryArt()
    /// The photos that lie on it, by the names of their files.
    var files: [String: Data] = [:]
}

/// Draws the pictures that are uploaded: exactly as large as a screen of a phone, as JPEG and
/// without anything the camera wrote about the place.
enum StoryRendering {
    static let size = CGSize(width: 1080, height: 1920)
    private static let quality: CGFloat = 0.88

    /// Nil when the photo can not be read.
    static func jpeg(of scene: StoryScene) async -> Data? {
        await Task.detached(priority: .userInitiated) { image(of: scene)?.jpegData(compressionQuality: quality) }.value
    }

    static func image(of scene: StoryScene) -> UIImage? {
        let back: (CGContext) -> Void
        switch scene.back {
        case .background(let background):
            back = { draw(background, in: $0, size: size) }
        case .photo(let file, let part, let fits):
            guard let photo = PickedPhoto.decode(file).map({ StoryLooks.apply(scene.art.look, to: $0) }) else { return nil }
            if fits {
                let glow = StoryGlow.image(of: photo)
                back = { context in
                    (glow ?? photo).draw(in: CGRect(origin: .zero, size: size))
                    let place = StoryFrameShape.place(of: photo.size, in: size)
                    context.shaded(0.4, 2.4) {
                        UIBezierPath(roundedRect: place, cornerRadius: StoryFrameShape.radius(in: size)).fill()
                    }
                    context.saveGState()
                    UIBezierPath(roundedRect: place, cornerRadius: StoryFrameShape.radius(in: size)).addClip()
                    photo.draw(in: place)
                    context.restoreGState()
                }
            } else {
                back = { _ in photo.draw(in: part.flatMap(showing) ?? covering(photo.size)) }
            }
        }
        let layers = scene.files.filter { scene.art.photos.contains($0.key) }.compactMapValues(PickedPhoto.decode)
        let strokes = scene.art.strokes.isEmpty ? nil : StoryInk.image(of: scene.art.strokes, width: size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Every client shows sRGB as it is meant.
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            back(context.cgContext)
            // An eraser takes away strokes, never the picture under them.
            strokes?.draw(in: CGRect(origin: .zero, size: size))
            let scale = size.width / StoryArt.canvas.width
            context.cgContext.scaleBy(x: scale, y: scale)
            StoryItemArt { layers[$0] }.draw(scene.art.items, in: context.cgContext, scale: scale)
        }
    }

    // MARK: Backgrounds

    static func draw(_ background: StoryBackground, in context: CGContext, size: CGSize) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return }
        func gradient(_ stops: [(position: Double, color: UIColor)]) -> CGGradient? {
            CGGradient(colorsSpace: space, colors: stops.map(\.color.cgColor) as CFArray, locations: stops.map { CGFloat($0.position) })
        }
        if let base = gradient(background.stops.map { ($0.position, UIColor(hex: $0.hex)) }) {
            context.drawLinearGradient(base, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        for light in background.lights {
            let center = CGPoint(x: light.x * size.width, y: light.y * size.height)
            guard let glow = gradient([(0, UIColor(hex: light.hex, alpha: light.strength)), (1, UIColor(hex: light.hex, alpha: 0))]) else { continue }
            context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: light.radius * size.width, options: [])
        }
    }

    // MARK: Photos

    /// The whole photo, so large that this part of it fills the picture.
    private static func showing(_ part: CGRect) -> CGRect? {
        guard part.width > 0, part.height > 0 else { return nil }
        let whole = CGSize(width: size.width / part.width, height: size.height / part.height)
        return CGRect(x: -part.minX * whole.width, y: -part.minY * whole.height, width: whole.width, height: whole.height)
    }

    private static func covering(_ photo: CGSize) -> CGRect {
        guard photo.width > 0, photo.height > 0 else { return CGRect(origin: .zero, size: size) }
        let scale = max(size.width / photo.width, size.height / photo.height)
        let drawn = CGSize(width: photo.width * scale, height: photo.height * scale)
        return CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
    }
}

/// A photo that is shown whole: a card that floats on its own colors.
enum StoryFrameShape {
    static func radius(in space: CGSize) -> CGFloat { space.width * 0.058 }

    /// With a little room at its sides, and never taller than the space between the bars.
    static func place(of photo: CGSize, in space: CGSize) -> CGRect {
        guard photo.width > 0, photo.height > 0 else { return CGRect(origin: .zero, size: space) }
        let room = CGSize(width: space.width * 0.93, height: space.height * 0.8)
        let scale = min(room.width / photo.width, room.height / photo.height)
        let drawn = CGSize(width: photo.width * scale, height: photo.height * scale)
        return CGRect(x: (space.width - drawn.width) / 2, y: (space.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
    }
}

/// The colors of a photo, melted together, for the room around it.
enum StoryGlow {
    /// Small, because there is nothing in it that needs detail.
    static func image(of photo: UIImage) -> UIImage? {
        let small = CGSize(width: 90, height: 160)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let copy = UIGraphicsImageRenderer(size: small, format: format).image { _ in
            let scale = max(small.width / max(1, photo.size.width), small.height / max(1, photo.size.height))
            let drawn = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            photo.draw(in: CGRect(x: (small.width - drawn.width) / 2, y: (small.height - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
        guard let source = copy.cgImage.map({ CIImage(cgImage: $0) }) else { return nil }
        let result = source.clampedToExtent().applyingGaussianBlur(sigma: 17)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.5, kCIInputBrightnessKey: -0.1, kCIInputContrastKey: 0.95])
            .cropped(to: source.extent)
        return CIContext().createCGImage(result, from: source.extent).map { UIImage(cgImage: $0) }
    }
}
