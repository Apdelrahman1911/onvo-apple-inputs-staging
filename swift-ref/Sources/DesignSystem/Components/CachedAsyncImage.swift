import SwiftUI

/// A near drop-in replacement for `AsyncImage` that adds a two-tier cache so feed
/// avatars and media don't re-download (or re-decode) every time a cell scrolls
/// back into view:
///   • in-memory `NSCache` of already-decoded `UIImage`s — instant on re-render
///   • on-disk `URLCache` (via a dedicated session) — survives across launches
///
/// The trailing closure takes the same `AsyncImagePhase` as `AsyncImage`, so call
/// sites only swap the type name.
@MainActor
struct CachedAsyncImage<Content: View>: View {
    private let url: URL?
    private let scale: CGFloat
    private let content: (AsyncImagePhase) -> Content

    @State private var phase: AsyncImagePhase = .empty

    init(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url
        self.scale = scale
        self.content = content
    }

    var body: some View {
        content(phase)
            // `id: url` reloads when the model swaps the URL and cancels the
            // in-flight load when the cell is recycled.
            .task(id: url) { await load() }
    }

    private func load() async {
        guard let url else { phase = .empty; return }

        if let cached = ImageCache.shared.image(for: url) {
            phase = .success(Image(uiImage: cached))
            return
        }

        // Only reset to the placeholder if we're not already showing this image
        // (avoids a flicker when SwiftUI re-runs the task for the same URL).
        if case .success = phase {} else { phase = .empty }

        do {
            let (data, _) = try await ImageLoader.session.data(from: url)
            guard !Task.isCancelled else { return }
            guard let image = UIImage(data: data, scale: scale) else {
                phase = .failure(URLError(.cannotDecodeContentData)); return
            }
            ImageCache.shared.insert(image, for: url)
            phase = .success(Image(uiImage: image))
        } catch is CancellationError {
            // Cell recycled before the load finished — keep whatever we had.
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failure(error)
        }
    }
}

/// Process-wide decoded-image cache. `NSCache` is thread-safe and evicts under
/// memory pressure on its own.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private let cache = NSCache<NSURL, UIImage>()

    private init() {
        cache.countLimit = 250
        cache.totalCostLimit = 64 * 1024 * 1024   // ~64 MB of decoded pixels
    }

    func image(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    func insert(_ image: UIImage, for url: URL) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: url as NSURL, cost: cost)
    }
}

/// Dedicated image session with a generous on-disk `URLCache`. Image URLs are
/// effectively immutable (new content ⇒ new path), so we prefer cached bytes.
enum ImageLoader {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024,
                                   diskCapacity: 256 * 1024 * 1024)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 20
        // Screenshot/demo mode: serve a generated gradient for story media so the
        // viewer renders real content offline (avatars use nil URLs → initials).
        if DemoMode.isActive {
            config.protocolClasses = [DemoURLProtocol.self] + (config.protocolClasses ?? [])
        }
        return URLSession(configuration: config)
    }()
}
