import CoreImage
import UIKit
import Vision

/// Lifts what stands in front out of a photo and gives it the white edge of a sticker.
enum StoryCutout {
    /// Nil when nothing stands out, or where the phone can not tell.
    static func make(from photo: UIImage) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = photo.cgImage else { return nil }
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(cgImage: source)
            guard (try? handler.perform([request])) != nil, let found = request.results?.first, !found.allInstances.isEmpty,
                  let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true)
            else { return nil }
            let lifted = CIImage(cvPixelBuffer: buffer)
            guard lifted.extent.width > 24, lifted.extent.height > 24,
                  let image = CIContext().createCGImage(lifted, from: lifted.extent) else { return nil }
            return edged(UIImage(cgImage: image))
        }.value
    }

    private static func edged(_ image: UIImage) -> UIImage {
        let edge = max(3, max(image.size.width, image.size.height) * 0.018)
        let space = CGRect(x: edge, y: edge, width: image.size.width, height: image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let white = UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            image.draw(at: .zero)
            context.cgContext.setBlendMode(.sourceIn)
            UIColor.white.setFill()
            context.cgContext.fill(CGRect(origin: .zero, size: image.size))
        }
        return UIGraphicsImageRenderer(size: CGSize(width: space.maxX + edge, height: space.maxY + edge), format: format).image { _ in
            for step in 0..<24 {
                let turn = Double(step) / 24 * 2 * .pi
                white.draw(in: space.offsetBy(dx: cos(turn) * edge, dy: sin(turn) * edge))
            }
            image.draw(in: space)
        }
    }
}
