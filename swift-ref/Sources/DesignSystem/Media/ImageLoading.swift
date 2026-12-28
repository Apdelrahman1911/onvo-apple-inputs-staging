import SwiftUI

enum ImagePhase {
    case loading
    case loaded(UIImage)
    /// There is no picture: no address, or it could not be loaded.
    case missing
}

/// Loads one picture for the view around it. `RemoteImage`, `CoverImage` and `Avatar` are
/// built on it; use it directly when a view depends on the picture itself.
///
/// A picture that is in memory is there in the first frame, so nothing blinks when a list
/// comes back. A smaller version stands in while the sharp one loads.
///
/// Lazy lists keep the state of every row they ever showed. A picture is therefore given up
/// when its view leaves the screen; otherwise a long list would hold all of its pictures,
/// far past the limit of the cache. The cache still has the recent ones when it returns.
struct ImageLoading<Content: View>: View {
    private let url: URL?
    private let target: ImageTarget?
    private let content: (ImagePhase) -> Content
    @State private var latest: Latest?
    @State private var isOnScreen = true

    /// - Parameter target: nil while the size is not known; nothing is loaded until then.
    init(url: URL?, target: ImageTarget?, @ViewBuilder content: @escaping (ImagePhase) -> Content) {
        self.url = url
        self.target = target
        self.content = content
    }

    /// What this view got for an address. It never shows the picture of another one.
    private struct Latest {
        let url: URL
        let image: UIImage?
    }

    var body: some View {
        // The stack is one lasting view. Without it, changing from the placeholder to the picture
        // would count as leaving the screen and coming back.
        ZStack { content(phase) }
            .task(id: request) { await load() }
            .onAppear { setOnScreen(true) }
            .onDisappear { setOnScreen(false) }
    }

    private var request: ImageRequest? {
        guard let url, let target else { return nil }
        return ImageRequest(url: url, target: target)
    }

    private var phase: ImagePhase {
        guard let url else { return .missing }
        guard isOnScreen else { return .loading }
        if let latest, latest.url == url { return latest.image.map(ImagePhase.loaded) ?? .missing }
        return ImageCache.shared.image(for: url).map(ImagePhase.loaded) ?? .loading
    }

    /// `onAppear` runs before the first frame, so a picture from the cache does not blink.
    private func setOnScreen(_ value: Bool) {
        guard value != isOnScreen else { return }
        var transaction = Transaction()
        // Runs in the middle of page transitions, which would animate the swap.
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isOnScreen = value
            // What failed is remembered: it would show the wrong placeholder on return.
            if !value, latest?.image != nil { latest = nil }
        }
    }

    private func load() async {
        guard let request else { return }
        while !Task.isCancelled {
            do {
                let result = try await ImagePipeline.shared.image(for: request)
                guard !Task.isCancelled else { return }
                show(result, for: request.url)
                return
            } catch {
                guard !Task.isCancelled else { return }
                // A blurry picture is better than none.
                if case .loading = phase { latest = Latest(url: request.url, image: nil) }
                guard let delay = ImagePipeline.shared.retryDelay(for: request.url) else { return }
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }

    private func show(_ result: ImagePipeline.Result, for url: URL) {
        let new = Latest(url: url, image: result.image)
        if case .loaded = phase {
            latest = new
        } else if result.isFromNetwork {
            withAnimation(OnvoMotion.fade) { latest = new }
        } else {
            latest = new
        }
    }
}
