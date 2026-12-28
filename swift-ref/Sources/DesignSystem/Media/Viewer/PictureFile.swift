import CoreTransferable
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

/// The original of a picture, for the share sheet and Photos.
///
/// The CDN keeps pictures as WebP, which many apps do not open. Photos gets a JPEG instead,
/// or a PNG when the picture is see-through. The share sheet always hands over a JPEG.
struct PictureFile: Transferable, Sendable {
    let url: URL

    struct Contents: Sendable {
        let data: Data
        let type: UTType
    }

    static var transferRepresentation: some TransferRepresentation {
        // One type that is known before the picture is loaded; every app takes JPEG.
        DataRepresentation(exportedContentType: .jpeg) { try await $0.jpeg() }
            .suggestedFileName("ONVO.jpg")
    }

    func contents() async throws -> Contents {
        let data = try await original()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let name = CGImageSourceGetType(source),
              let type = UTType(name as String) else { throw ImageError.unreadable }
        let widelySupported: [UTType] = [.jpeg, .png, .heic, .gif]
        if widelySupported.contains(type) { return Contents(data: data, type: type) }

        let image = try ImageDecoder.decode(data, for: .detail).image
        let still = image.images?.first ?? image
        if still.isSeeThrough, let png = still.pngData() { return Contents(data: png, type: .png) }
        guard let jpeg = still.jpegData(compressionQuality: 0.95) else { throw ImageError.unreadable }
        return Contents(data: jpeg, type: .jpeg)
    }

    /// The largest stored size, or the address itself for uploads that do not have it.
    private func original() async throws -> Data {
        let largest = MediaURL.identity(of: url)
        if largest != url, let data = try? await ImagePipeline.shared.data(for: largest) { return data }
        return try await ImagePipeline.shared.data(for: url)
    }

    private func jpeg() async throws -> Data {
        let original = try await contents()
        if original.type == .jpeg { return original.data }
        guard let jpeg = UIImage(data: original.data)?.jpegData(compressionQuality: 0.95) else { throw ImageError.unreadable }
        return jpeg
    }
}

private extension UIImage {
    var isSeeThrough: Bool {
        switch cgImage?.alphaInfo {
        case .none?, .noneSkipFirst?, .noneSkipLast?, nil: false
        default: true
        }
    }
}

/// Adds pictures to Photos. The app may only add; it never sees the library.
enum PhotoLibrary {
    enum SaveError: Error { case denied }

    static func save(_ file: PictureFile) async throws {
        let contents = try await file.contents()
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: contents.data, options: nil)
        }
    }
}
