import UIKit

extension MediaUploader {
    /// Draws the picture smaller, uploads it, and returns what a publish request needs.
    static func upload(image: UIImage, kind: UploadsAPI.Kind, api: OnvoAPI, maxDimension: CGFloat? = nil,
                       quality: CGFloat? = nil, progress: (@Sendable (Double) -> Void)? = nil) async throws -> Uploaded {
        guard let data = image.jpeg(maxPixels: maxDimension ?? kind.maxPixels, quality: quality ?? 0.85,
                                    maxBytes: kind.maxBytes) else {
            throw UploadError.encodeFailed
        }
        return try await upload(data: data, kind: kind, uploads: api.uploads, progress: progress)
    }
}

extension UploadsAPI.Kind {
    /// The longest side in pixels: what the largest crop of the server needs.
    var maxPixels: CGFloat {
        switch self {
        case .avatar: 1024
        case .messageMedia, .replyMedia: 1600
        case .header, .story, .gameImage: 1920
        }
    }
}

private extension UIImage {
    /// Lowers the quality until the file fits. Nil when it never does, or there is no picture.
    func jpeg(maxPixels: CGFloat, quality: CGFloat, maxBytes: Int) -> Data? {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let ratio = min(1, maxPixels / max(pixels.width, pixels.height))
        let target = CGSize(width: max(1, (pixels.width * ratio).rounded()), height: max(1, (pixels.height * ratio).rounded()))
        let format = UIGraphicsImageRendererFormat()
        // Without it the renderer multiplies by the scale of the screen.
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: target, format: format).image { context in
            // JPEG has no transparency, and clear parts would turn black.
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            draw(in: CGRect(origin: .zero, size: target))
        }
        for step in stride(from: quality, through: 0.4, by: -0.15) {
            if let data = drawn.jpegData(compressionQuality: step), data.count <= maxBytes { return data }
        }
        return nil
    }
}
