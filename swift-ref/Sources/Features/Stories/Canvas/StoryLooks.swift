import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Colors a picture. What it does to a small preview it does to the finished picture.
enum StoryLooks {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// The picture itself when there is nothing to do, or when it can not be done.
    /// - Parameter blocks: how many of them stand next to each other in a pixel picture.
    static func apply(_ look: StoryLook, to image: UIImage, blocks: CGFloat = 72) -> UIImage {
        guard look != .none, let source = CIImage(image: image) else { return image }
        let result = filtered(source, look, blocks).cropped(to: source.extent)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let drawn = context.createCGImage(result, from: source.extent, format: .RGBA8, colorSpace: space) else { return image }
        return UIImage(cgImage: drawn, scale: image.scale, orientation: .up)
    }

    private static func filtered(_ image: CIImage, _ look: StoryLook, _ count: CGFloat) -> CIImage {
        switch look {
        case .none: return image
        case .vivid: return toned(vibrant(image, 0.55), saturation: 1.12, contrast: 1.08)
        case .golden: return toned(warmed(vibrant(image, 0.2), 8600), saturation: 1.08, contrast: 1.04, brightness: 0.01)
        case .frost: return toned(warmed(image, 5000), saturation: 0.9, contrast: 1.06, brightness: 0.02)
        case .film:
            // Blacks that are not quite black, and highlights that give in.
            let curve = CIFilter.toneCurve()
            curve.inputImage = toned(warmed(image, 7100), saturation: 0.82)
            (curve.point0, curve.point1) = (CGPoint(x: 0, y: 0.09), CGPoint(x: 0.25, y: 0.27))
            (curve.point2, curve.point3, curve.point4) = (CGPoint(x: 0.5, y: 0.53), CGPoint(x: 0.75, y: 0.77), CGPoint(x: 1, y: 0.94))
            return shaded(curve.outputImage ?? image, 0.5)
        case .dream:
            let bloom = CIFilter.bloom()
            bloom.inputImage = image.clampedToExtent()
            bloom.intensity = 0.75
            bloom.radius = Float(side(image) * 0.02)
            return toned(bloom.outputImage ?? image, saturation: 1.1, brightness: 0.02)
        case .mono:
            let mono = CIFilter.photoEffectMono()
            mono.inputImage = image
            return mono.outputImage ?? image
        case .noir:
            let noir = CIFilter.photoEffectNoir()
            noir.inputImage = image
            return shaded(noir.outputImage ?? image, 0.9)
        case .pixel:
            let blocks = CIFilter.pixellate()
            blocks.inputImage = toned(vibrant(image, 0.4), saturation: 1.15, contrast: 1.05).clampedToExtent()
            blocks.center = CGPoint(x: image.extent.minX, y: image.extent.minY)
            blocks.scale = Float(max(2, (side(image) / count).rounded()))
            return blocks.outputImage ?? image
        }
    }

    private static func side(_ image: CIImage) -> CGFloat { min(image.extent.width, image.extent.height) }

    private static func toned(_ image: CIImage, saturation: Float = 1, contrast: Float = 1, brightness: Float = 0) -> CIImage {
        let filter = CIFilter.colorControls()
        filter.inputImage = image
        (filter.saturation, filter.contrast, filter.brightness) = (saturation, contrast, brightness)
        return filter.outputImage ?? image
    }

    private static func vibrant(_ image: CIImage, _ amount: Float) -> CIImage {
        let filter = CIFilter.vibrance()
        filter.inputImage = image
        filter.amount = amount
        return filter.outputImage ?? image
    }

    /// Above 6500 it gets warmer, below colder.
    private static func warmed(_ image: CIImage, _ kelvin: CGFloat) -> CIImage {
        let filter = CIFilter.temperatureAndTint()
        filter.inputImage = image
        filter.neutral = CIVector(x: kelvin, y: 0)
        filter.targetNeutral = CIVector(x: 6500, y: 0)
        return filter.outputImage ?? image
    }

    private static func shaded(_ image: CIImage, _ strength: Float) -> CIImage {
        let filter = CIFilter.vignette()
        filter.inputImage = image
        (filter.intensity, filter.radius) = (strength, 1.6)
        return filter.outputImage ?? image
    }
}
