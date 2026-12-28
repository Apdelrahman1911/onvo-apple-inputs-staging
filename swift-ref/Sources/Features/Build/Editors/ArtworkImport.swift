import PhotosUI
import SwiftUI

/// Turns photos and files into pictures of a game: any format becomes a JPEG that the server takes.
enum ArtworkImport {
    enum Failure: Error { case unreadable }

    /// One after another, because a photo of 48 megapixels takes a lot of memory. All or none.
    static func photos(_ items: [PhotosPickerItem]) async throws -> [Data] {
        var pictures: [Data] = []
        for item in items {
            guard let image = await PickedPhoto.load(item), let data = await jpeg(image) else { throw Failure.unreadable }
            pictures.append(data)
        }
        return pictures
    }

    static func files(_ urls: [URL]) async throws -> [Data] {
        var pictures: [Data] = []
        for url in urls {
            guard let data = await read(url) else { throw Failure.unreadable }
            pictures.append(data)
        }
        return pictures
    }

    private static func read(_ url: URL) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
            // Waits for a file that is still in iCloud.
            var data: Data?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { data = try? Data(contentsOf: $0) }
            return data.flatMap(PickedPhoto.decode).flatMap(encode)
        }.value
    }

    private static func jpeg(_ image: UIImage) async -> Data? {
        await Task.detached(priority: .userInitiated) { encode(image) }.value
    }

    private static func encode(_ image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let ratio = min(1, 1920 / max(pixels.width, pixels.height))
        let target = CGSize(width: max(1, (pixels.width * ratio).rounded()), height: max(1, (pixels.height * ratio).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        for quality in [0.88, 0.75, 0.6, 0.45] {
            if let data = drawn.jpegData(compressionQuality: quality), data.count <= GameLimits.imageBytes { return data }
        }
        return nil
    }
}

/// A picture of the listing, saved or still on this phone.
struct ArtworkImage: View {
    let art: Artwork
    let title: String
    let file: URL?
    @State private var picture: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let address = art.address {
                    RemoteImage(address) { CoverPlaceholder(title: title, showsInitial: $0 == .missing) }
                } else if let picture {
                    Image(uiImage: picture).resizable().scaledToFill()
                } else {
                    CoverPlaceholder(title: title, showsInitial: false)
                }
            }
            .clipped()
            .task(id: file) {
                guard let file, picture == nil else { return }
                picture = await Task.detached(priority: .userInitiated) {
                    guard let data = try? Data(contentsOf: file), let image = PickedPhoto.decode(data) else { return nil }
                    // Eight of them at full size would be too much to keep.
                    return await image.byPreparingThumbnail(ofSize: CGSize(width: 960, height: 960 * image.size.height / max(image.size.width, 1)))
                }.value
            }
    }
}
