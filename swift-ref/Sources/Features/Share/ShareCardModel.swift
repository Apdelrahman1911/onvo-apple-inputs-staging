import Observation
import SwiftUI
import UIKit

/// The pictures of one share sheet: what they show, and a small copy of every look.
@MainActor @Observable
final class ShareCardModel {
    private(set) var item: ShareItem
    private(set) var data: ShareCardData
    private(set) var designs: [ShareDesign]
    /// The photos are there, or will not come. Before that a picture would show placeholders.
    private(set) var isReady = false
    /// Drawing all looks again with every movement would drop frames, so small ones are kept.
    private(set) var small: [ShareCanvas: [ShareDesign: UIImage]] = [:]

    @ObservationIgnored private var photos: Photos?

    private struct Photos {
        var avatar, guest, art, melted, duotone: UIImage?
    }

    init(item: ShareItem) {
        self.item = item
        data = ShareCardData(item)
        designs = ShareDesign.all(for: item.kind, hasArt: item.art != nil)
    }

    /// The same piece in other words, such as an invitation instead of the game.
    func show(_ next: ShareItem) {
        guard next != item else { return }
        item = next
        designs = ShareDesign.all(for: next.kind, hasArt: next.art != nil)
        small = [:]
        fill()
    }

    /// - Parameter viewer: the account, which decides if a profile speaks for itself. Also knows the picture for people without a name.
    func load(_ viewer: Status?) async {
        guard photos == nil, item.hasPicture else { return }
        let isGuest = item.author.id == Author.guest.id
        let own = isGuest ? nil : item.author.avatarUrlLarge ?? item.author.avatarUrl
        async let face = Self.photo(own, .avatar)
        async let guest = Self.photo(viewer?.guestAvatarUrl, .avatar)
        async let art = Self.photo(item.art, .detail)
        var found = await Photos(avatar: face, guest: guest, art: art)
        if isGuest { found.avatar = found.guest }
        if let source = found.art ?? found.avatar {
            (found.melted, found.duotone) = await Task.detached(priority: .userInitiated) { (CardShare.melt(source), CardShare.duotone(source)) }.value
        }
        guard !Task.isCancelled else { return }
        photos = found
        isMine = viewer?.user.username == item.author.username
        fill()
        isReady = true
    }

    @ObservationIgnored private var isMine = true

    private func fill() {
        var next = ShareCardData(item)
        next.isMine = isMine
        (next.avatar, next.guestAvatar, next.art, next.melted) = (photos?.avatar, photos?.guest, photos?.art, photos?.melted)
        next.duotone = photos?.duotone
        next.code = item.url.flatMap { QRCode.image(for: $0, side: 480) }
        data = next
    }

    /// A small copy, drawn when it is first asked for.
    func drawSmall(_ design: ShareDesign, on canvas: ShareCanvas) {
        guard isReady, small[canvas]?[design] == nil else { return }
        small[canvas, default: [:]][design] = CardShare.image(design, data, on: canvas, scale: 0.95)
    }

    func drawAll(on canvas: ShareCanvas) async {
        for design in designs {
            guard !Task.isCancelled else { return }
            drawSmall(design, on: canvas)
            await Task.yield()
        }
    }

    /// 1080 pixels wide.
    func picture(_ design: ShareDesign, on canvas: ShareCanvas) -> UIImage? { CardShare.image(design, data, on: canvas) }

    private static func photo(_ address: String?, _ target: ImageTarget?) async -> UIImage? {
        guard let url = MediaURL.resolve(address), let target else { return nil }
        return try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: target)).image
    }
}

private extension Optional where Wrapped == ImageTarget {
    static var avatar: ImageTarget? { ImageTarget(size: CGSize(width: 220, height: 220), scale: 3) }
}
