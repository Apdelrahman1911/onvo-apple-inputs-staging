import UIKit

/// Decoded pictures in memory, one per picture: the largest that was needed so far.
/// The bytes stay on disk (see `ImageLoader`), so dropping one costs a few milliseconds.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()

    struct Hit {
        let image: UIImage
        let isSharp: Bool
    }

    private let lock = NSLock()
    private var store: CostCache<URL, DecodedImage>

    private init() {
        let megabyte = 1024 * 1024
        let share = Int(ProcessInfo.processInfo.physicalMemory / 40)
        store = CostCache(limit: min(max(share, 64 * megabyte), 160 * megabyte))
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(empty), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        center.addObserver(self, selector: #selector(shrink), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    /// The picture at any size, to have something to show at once.
    func image(for url: URL) -> UIImage? {
        lock.withLock { store.value(for: MediaURL.identity(of: url))?.image }
    }

    func hit(for request: ImageRequest) -> Hit? {
        guard let decoded = lock.withLock({ store.value(for: MediaURL.identity(of: request.url)) }) else { return nil }
        let isSharp = decoded.isFullSize || request.target.isCovered(byWidth: decoded.pixelWidth, height: decoded.pixelHeight)
        return Hit(image: decoded.image, isSharp: isSharp)
    }

    func insert(_ decoded: DecodedImage, for url: URL) {
        let key = MediaURL.identity(of: url)
        lock.withLock {
            // A thumbnail that arrives late must not replace the large picture.
            if let old = store.value(for: key), old.pixelWidth > decoded.pixelWidth { return }
            store.insert(decoded, for: key, cost: decoded.cost)
        }
    }

    @objc func empty() { lock.withLock { store.trim(to: 0) } }

    /// An app that takes less memory in the background is less likely to be closed there.
    /// What was on screen last stays, so it is still there on return.
    @objc private func shrink() { lock.withLock { store.trim(to: store.limit / 3) } }
}

private extension DecodedImage {
    var cost: Int {
        // Repeated frames of an animation share one bitmap. Rows can be padded, and pictures
        // with more than 8 bits per color take twice the memory, so the bitmap is asked.
        var seen = Set<ObjectIdentifier>()
        return (image.images ?? [image])
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
            .reduce(0) { $0 + ($1.cgImage.map { $0.bytesPerRow * $0.height } ?? 0) }
    }
}
