import SwiftUI

/// The one thing attached to a post: a game, a film, a song, a photo or an old video.
struct PostMediaView: View {
    let post: Message
    /// A question shows its game, but its invitation is not for the reader.
    var isQuestion = false
    /// At the top of its thread a photo takes its own shape as soon as it is known. In a list it
    /// waits for the next time, because rows must not jump.
    var isPage = false

    var body: some View {
        if isQuestion, post.flagged {
            EmptyView()
        } else if let attachment = post.attachment {
            switch attachment.content {
            case .game(let game):
                GameShareCard(ref: game, source: isQuestion || post.isComment ? nil : .message(post.id), size: .post,
                              createdAt: RelativeTime.date(from: post.createdAt), author: post.writer)
            case .movie, .tv, .song:
                if let resource = attachment.resource {
                    ResourceCard(resource: resource).accessibilityLabel(PostSpeech.attachment(post) ?? "")
                } else {
                    Unavailable()
                }
            // A game that is not valid, or something newer than this app: the text says enough.
            case nil: EmptyView()
            }
        } else {
            file
        }
    }

    @ViewBuilder
    private var file: some View {
        switch MediaAttachment(address: post.mediaUrl, type: post.mediaType, media: nil) {
        case .picture(let address): CardPhoto(address: address, author: post.writer, settles: isPage)
        case .video(let url):
            VideoEmbed(url: url)
                .aspectRatio(16 / 9, contentMode: .fit)
                .onvoCorners(OnvoRadius.xl)
                .artEdge(OnvoRadius.xl)
        case .link(let target): LinkCard(target: target)
        case .unavailable: Unavailable()
        case .resource, nil: EmptyView()
        }
    }

    private struct Unavailable: View {
        var body: some View {
            Text(tr("notif.unavailable")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
    }
}

extension PostMedia {
    /// The card of a film, a show or a song. Nil when the provider no longer knows it.
    var resource: MediaResource? {
        var details: [String: AnyCodableValue] = [:]
        details["overview"] = meta.overview.map(AnyCodableValue.string)
        details["rate"] = meta.rate.map(AnyCodableValue.double)
        details["runtime"] = meta.runtime.map(AnyCodableValue.int)
        details["year"] = meta.year.map(AnyCodableValue.int)
        // Only Spotify may open from here. The address comes with the post, not from us.
        if type == "song", let url = meta.url, let parts = URLComponents(string: url),
           parts.scheme == "https", parts.host == "open.spotify.com" {
            details["url"] = .string(url)
        }
        var fields: [String: AnyCodableValue] = ["title": .string(title), "meta": .object(details)]
        fields["image"] = image.map(AnyCodableValue.string)
        fields["backdrop"] = backdrop.map(AnyCodableValue.string)
        fields["subtitle"] = subtitle.map(AnyCodableValue.string)
        return MediaResource(type: type, media: AnyCodable(.object(fields)))
    }
}

/// A photo at the width of the card, in its own shape as far as a feed allows it. Until the
/// shape is known it is 4:3, and it stays what it was while it is on screen: nothing jumps.
struct CardPhoto: View {
    let address: String
    let author: Author
    var settles = false

    @Namespace private var pictures
    @State private var viewer: MediaViewerRequest?
    @State private var ratio: CGFloat?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let item = MediaItem(address)
        Button { viewer = MediaViewerRequest([item], start: item.id) } label: {
            RemoteImage(address) { MissingPicture(absence: $0) }
                .aspectRatio(ratio ?? PhotoShapes.ratio(of: address), contentMode: .fit)
                .onvoCorners(OnvoRadius.xl)
                .artEdge(OnvoRadius.xl)
        }
        .buttonStyle(.pressable)
        .mediaViewerSource(item.id, in: pictures)
        .mediaViewer($viewer, from: pictures)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(tr("feed.a11y.photo", ["name": author.isGuest ? tr("guest.name") : author.name]))
        .accessibilityHint(tr("media.openHint"))
        .accessibilityAddTraits(.isImage)
        .task(id: address) { if settles { await settle() } }
        .onAppear { if ratio == nil { ratio = PhotoShapes.ratio(of: address) } }
        // Known from now on, for the next time this photo comes up.
        .onDisappear { PhotoShapes.learn(address) }
    }

    private func settle() async {
        guard let url = MediaURL.resolve(address),
              let target = ImageTarget(size: CGSize(width: 360, height: 270), scale: displayScale),
              (try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target))) != nil,
              !Task.isCancelled else { return }
        withOnvoAnimation { ratio = PhotoShapes.ratio(of: address) }
    }
}

/// The shapes of photos that were loaded in this session.
@MainActor
enum PhotoShapes {
    private static var known: [String: CGFloat] = [:]

    static func ratio(of address: String) -> CGFloat {
        learn(address)
        return known[address] ?? 4 / 3
    }

    static func learn(_ address: String) {
        guard known[address] == nil, let url = MediaURL.resolve(address),
              let size = ImageCache.shared.image(for: url)?.size, size.height > 0 else { return }
        if known.count > 2000 { known.removeAll() }
        known[address] = min(max(size.width / size.height, 4 / 5), 2)
    }
}
