import ImageIO
import UIKit

struct DecodedImage: @unchecked Sendable {
    /// An animated picture carries its frames in `images`.
    let image: UIImage
    /// Nothing sharper exists, so a larger target has to make do with this one.
    var isFullSize: Bool

    var pixelWidth: Int { image.cgImage?.width ?? image.images?.first?.cgImage?.width ?? 0 }
    var pixelHeight: Int { image.cgImage?.height ?? image.images?.first?.cgImage?.height ?? 0 }
}

/// Decodes with ImageIO at the size that is shown, never larger. Runs off the main thread.
enum ImageDecoder {
    /// An animation over this limit loses frames before it takes memory from the rest of the app.
    private static let animationBudget = 24 * 1024 * 1024

    static func decode(_ data: Data, for target: ImageTarget) throws -> DecodedImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let size = pixelSize(of: source) else { throw ImageError.unreadable }
        let longestSide = target.longestSide(forWidth: size.width, height: size.height)
        guard let image = animation(source, longestSide: longestSide) ?? frame(0, of: source, longestSide: longestSide)
        else { throw ImageError.unreadable }
        return DecodedImage(image: image, isFullSize: longestSide >= min(max(size.width, size.height), ImageTarget.longestAllowed))
    }

    private static func frame(_ index: Int, of source: CGImageSource, longestSide: Int) -> UIImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Applies the rotation of photos that carry one.
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Decodes now, not on the main thread at the first draw.
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, index, options).map { UIImage(cgImage: $0) }
    }

    /// The size as it is shown, after rotation.
    private static func pixelSize(of source: CGImageSource) -> (width: Int, height: Int)? {
        guard let info = properties(of: source, at: 0),
              let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0 else { return nil }
        // Orientations 5 to 8 lie on their side.
        let isSideways = (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return isSideways ? (height, width) : (width, height)
    }

    private static func properties(of source: CGImageSource, at index: Int) -> [CFString: Any]? {
        CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
    }

    // MARK: Animation

    private static func animation(_ source: CGImageSource, longestSide: Int) -> UIImage? {
        let count = CGImageSourceGetCount(source)
        guard count > 1, delay(of: 0, in: source) != nil, let first = frame(0, of: source, longestSide: longestSide)?.cgImage
        else { return nil }
        let cost = first.bytesPerRow * first.height * count
        let timing = AnimationTiming(delays: (0..<count).map { delay(of: $0, in: source) ?? 0 },
                                     every: Int((Double(cost) / Double(animationBudget)).rounded(.up)))
        let frames = timing.kept.compactMap { frame($0, of: source, longestSide: longestSide) }
        // A file that breaks off in the middle still has its first picture.
        guard frames.count == timing.kept.count, frames.count > 1 else { return nil }
        return UIImage.animatedImage(with: timing.schedule.map { frames[$0] }, duration: timing.duration)
    }

    /// Nil when the file is not animated. A HEIC photo can hold several images, too.
    private static func delay(of index: Int, in source: CGImageSource) -> TimeInterval? {
        guard let info = properties(of: source, at: index) else { return nil }
        for (format, delay, fallback) in delayKeys {
            guard let entry = info[format] as? [CFString: Any] else { continue }
            if let value = (entry[delay] ?? entry[fallback]) as? Double { return value }
        }
        return nil
    }

    private static var delayKeys: [(CFString, CFString, CFString)] { [
        (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
        (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
        (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
        (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime),
    ] }
}
