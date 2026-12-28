import SwiftUI

/// The media of a post, question or message: a photo, a video, a film, a song or a link.
/// Shared games and rooms have their own cards.
struct MediaEmbed: View {
    let url: String
    let type: String?
    var maxHeight: CGFloat = 360
    var media: AnyCodable? = nil

    var body: some View {
        switch MediaAttachment(address: url, type: type, media: media) {
        case .resource(let resource):
            ResourceCard(resource: resource)
        case .picture(let address):
            MediaGrid([MediaItem(address)], maxHeight: maxHeight)
        case .video(let url):
            VideoEmbed(url: url)
                .frame(maxWidth: .infinity)
                .frame(height: maxHeight * 0.7)
                .onvoCorners(OnvoRadius.xl)
                .artEdge(OnvoRadius.xl)
        case .link(let target):
            LinkCard(target: target)
        case .unavailable:
            Text(tr("notif.unavailable"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
        case nil:
            EmptyView()
        }
    }
}
