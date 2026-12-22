import SwiftUI

/// Full-screen profile-photo viewer (Instagram-style): the avatar enlarged on a
/// dimmed backdrop, pinch-to-zoom, tap or swipe-down to dismiss.
struct AvatarViewer: View {
    let url: String?
    /// The 400×400+ companion sent by the API next to `avatar_url`. When
    /// present we render it directly — no client-side URL-swap. Falls back
    /// to the local `largeURL` derivation for stale cached DTOs that
    /// pre-date the `avatar_url_large` field.
    let urlLarge: String?
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @State private var dragY: CGFloat = 0

    init(url: String?, urlLarge: String? = nil, name: String) {
        self.url = url
        self.urlLarge = urlLarge
        self.name = name
    }

    var body: some View {
        ZStack {
            Color.black.opacity(max(0, 1 - dragY / 400)).ignoresSafeArea()

            // Prefer the server-provided large URL; otherwise derive it from
            // the small URL's path (works for anything Oblien serves — a
            // vestigial fallback while old cached responses drain).
            Avatar(url: bigUrl ?? url, name: name, size: 300,
                   fallbackURL: bigUrl == nil ? nil : url)
                .scaleEffect(max(1, zoom))
                .offset(y: dragY)
                .gesture(
                    MagnifyGesture()
                        .onChanged { zoom = $0.magnification }
                        .onEnded { _ in withAnimation(.spring(response: 0.3)) { zoom = 1 } }
                )
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(.black.opacity(0.4), in: Circle())
            }
            .padding(OnvoSpacing.lg)
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .gesture(
            DragGesture()
                .onChanged { if $0.translation.height > 0 { dragY = $0.translation.height } }
                .onEnded { if $0.translation.height > 120 { dismiss() } else { withAnimation(.spring) { dragY = 0 } } }
        )
        .presentationBackground(.clear)
        .statusBarHidden()
    }

    /// Best big-image URL for the fullscreen viewer. Prefers the API's
    /// `avatar_url_large` (populated on every author DTO); only reaches the
    /// URL-swap when we're rendering an Author from a cached response that
    /// predates the field. Once caches turn over, this whole fallback
    /// becomes dead code and can be removed.
    private var bigUrl: String? {
        if let urlLarge, !urlLarge.isEmpty { return urlLarge }
        return derivedLargeURL
    }

    /// Legacy derivation: swap `/profile/` for `/profile_large/` in the
    /// avatar path. Returns nil when the path has no such segment — data
    /// URLs and provider photos are then shown unchanged, and the swap
    /// can never fabricate a broken path silently.
    private var derivedLargeURL: String? {
        guard let url, !url.isEmpty else { return nil }
        let marker = "/profile/"
        guard let range = url.range(of: marker, options: .backwards) else { return nil }
        return url.replacingCharacters(in: range, with: "/profile_large/")
    }
}
