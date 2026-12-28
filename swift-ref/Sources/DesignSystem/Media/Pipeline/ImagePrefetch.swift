import SwiftUI

extension ImagePipeline {
    /// Loads pictures that are about to appear, a few at a time so the ones on screen keep
    /// most of the connection. Ends early when the calling task is cancelled.
    func prefetch(_ requests: [ImageRequest]) async {
        var waiting = requests[...]
        await withTaskGroup(of: Void.self) { group in
            func addNext() {
                guard !Task.isCancelled, let request = waiting.popFirst() else { return }
                group.addTask(priority: .utility) { _ = try? await self.image(for: request) }
            }
            for _ in 0..<3 { addNext() }
            while await group.next() != nil { addNext() }
        }
    }
}

extension View {
    /// Prepares the pictures of the next page or the next card while this view is visible.
    ///
    /// - Parameter size: the size in points at which they will appear.
    func prefetchImages(_ addresses: [String?], size: CGSize) -> some View {
        modifier(ImagePrefetchModifier(urls: addresses.compactMap { MediaURL.resolve($0) }, size: size))
    }
}

private struct ImagePrefetchModifier: ViewModifier {
    let urls: [URL]
    let size: CGSize
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        content.task(id: urls) {
            guard let target = ImageTarget(size: size, scale: displayScale) else { return }
            await ImagePipeline.shared.prefetch(urls.map { ImageRequest(url: $0, target: target) })
        }
    }
}
