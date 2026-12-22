import SwiftUI
import AVKit

/// Renders an attached media item: a player for video, an image otherwise, and
/// a tappable link chip for rich-link types (music/movie). Mirrors the web
/// `MediaEmbed` (video → <video>, else <img>).
struct MediaEmbed: View {
    let url: String
    let type: String?
    var maxHeight: CGFloat = 360
    var media: AnyCodable? = nil

    private var resolved: URL? {
        if url.isEmpty { return nil }
        if url.hasPrefix("http") || url.hasPrefix("data:") { return URL(string: url) }
        return URL(string: url, relativeTo: OnvoConfig.webBaseURL)
    }
    private var isVideo: Bool { (type ?? "").hasPrefix("video") }
    /// Media rendered inline. A "draw"/"drawing" is an uploaded raster image (the
    /// web renders it as an <img> too), so it belongs here — the chip is only for
    /// link-only types (music/movie).
    private var isImageOrVideo: Bool {
        let t = type ?? ""
        return t.hasPrefix("image") || t.hasPrefix("video") || t == "draw" || t == "drawing"
            || url.hasPrefix("http") || url.hasPrefix("data:")
    }

    var body: some View {
        if let info = media?.value.object, type == "movie" || type == "song" || type == "music" {
            let item = CatalogLabel(title: info["title"]?.string ?? tr("notif.unavailable"),
                                    subtitle: info["subtitle"]?.string, artwork: info["image"]?.string)
            if let raw = info["meta"]?.object?["url"]?.string,
               let link = URL(string: raw), link.scheme == "https", link.host == "open.spotify.com" {
                Link(destination: link) { item }
            } else {
                item
            }
        } else if let resolved, isImageOrVideo {
            Group {
                if isVideo {
                    VideoPlayer(player: AVPlayer(url: resolved))
                        .frame(maxWidth: .infinity)
                        .frame(height: maxHeight * 0.7)
                } else {
                    CachedAsyncImage(url: resolved) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFill()
                        case .empty: Rectangle().fill(Color(.secondarySystemFill)).skeleton()
                        default: Rectangle().fill(Color(.secondarySystemFill))
                            .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    // Fixed height (not maxHeight): the loading placeholder is an
                    // intrinsic-size-less Rectangle, so a maxHeight *cap* let it
                    // collapse to a sliver skeleton. A definite height reserves the
                    // media box up front (matches the video branch) — image fills + clips.
                    .frame(height: maxHeight)
                    .clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06)))
        } else if let mediaType = type {
            // Rich-link types (music/movie/drawing) — compact chip, opens the link.
            mediaChip(mediaType)
        }
    }

    @ViewBuilder
    private func mediaChip(_ mediaType: String) -> some View {
        let label = Label(mediaType.capitalized, systemImage: symbol(mediaType))
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .foregroundStyle(.secondary)
        if let resolved { Link(destination: resolved) { label } } else { label }
    }

    private func symbol(_ type: String) -> String {
        switch type.lowercased() {
        case "music": "music.note"; case "movie": "film"
        case "draw", "drawing": "scribble"; default: "paperclip"
        }
    }
}

/// A quoted post embed (Twitter-style "quoting @user" card). Taps through to the
/// quoted thread.
struct QuotedPost: View {
    let quote: Message.Quote

    var body: some View {
        let card = VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Avatar(url: quote.isAnonymous ? nil : quote.author?.avatarUrl,
                       name: quote.author?.name ?? tr("guest.name"), size: 20, isGuest: quote.isAnonymous)
                if quote.isAnonymous {
                    Text(tr("guest.name")).font(.caption.weight(.semibold))
                } else if let author = quote.author {
                    Text(author.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Text("@\(author.username)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if let body = quote.body, !body.isEmpty {
                Text(body).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.md)
        .overlay(
            RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )

        if let postId = quote.postId {
            NavigationLink(value: Route.thread(postId: postId)) { card }.buttonStyle(.plain)
        } else {
            card
        }
    }
}

struct CatalogLabel: View {
    let title: String
    let subtitle: String?
    let artwork: String?

    var body: some View {
        HStack(spacing: 12) {
            if let artwork, let url = URL(string: artwork), url.scheme == "https" {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: { Color.secondary.opacity(0.1) }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                if let subtitle { Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))
    }
}
