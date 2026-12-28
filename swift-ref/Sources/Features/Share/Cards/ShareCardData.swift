import SwiftUI
import UIKit

/// What a picture says. The design decides only how it looks.
struct ShareCardData {
    let kind: ShareItem.Kind
    let name: String
    let username: String
    let marks: [BadgeMark]
    /// The post, the answer, the bio, or the genre and players of a game.
    let words: String?
    let question: String?
    /// The name of a game, a room, a film or a song.
    let title: String?
    /// Without the scheme, as people write it: onvo.me/maya.
    let address: String
    /// A business has a square picture.
    let isBusiness: Bool
    /// The person shares something of their own, so the picture speaks for them.
    var isMine = true

    var avatar: UIImage?
    /// The picture ONVO shows for people who ask without a name.
    var guestAvatar: UIImage?
    var art: UIImage?
    /// The colors of the art or the face, without anything to recognize in them.
    var melted: UIImage?
    /// The art or the face in ink and lime.
    var duotone: UIImage?
    var code: UIImage?

    init(_ item: ShareItem) {
        kind = item.kind
        name = item.author.name
        // Everybody without an account shares one name, and it leads nowhere.
        username = item.author.id == Author.guest.id ? "" : item.author.username
        marks = item.author.badgeMarks.filter { $0.business == nil }
        isBusiness = AvatarShape(item.author.avatarUrl).isSquare
        words = Self.clean(item.text)
        question = Self.clean(item.question)
        title = Self.clean(item.title)
        // The long address of a post says nothing. The one of its author can be typed.
        let isShort = username.isEmpty || [.game, .invite, .room].contains(item.kind)
        address = OnvoFormat.leftToRight(isShort ? "onvo.me" : MemberAddress.text(MemberAddress.profile(username)))
    }

    var isGame: Bool { [.game, .invite, .room].contains(kind) }
    var picture: UIImage? { art ?? avatar }
    var initial: String { name.first.map { String($0).uppercased() } ?? "?" }
    var handle: String? { username.isEmpty ? nil : OnvoFormat.leftToRight("@\(username)") }

    /// The largest words.
    @MainActor var headline: String {
        switch kind {
        case .game, .invite, .room: title ?? "ONVO"
        case .profile: name
        case .messageLink: call ?? name
        case .question: question ?? ""
        case .post, .story: words ?? question ?? title ?? name
        }
    }

    /// The question above an answer. A question on its own is the headline.
    var asked: String? { kind == .post && words != nil ? question : nil }

    /// The quiet lines below the headline.
    var details: String? { isGame || kind == .profile ? words : nil }

    /// What people should do when they see it.
    @MainActor var call: String? {
        switch kind {
        case .post, .story: nil
        case .profile: tr(isMine ? "share.call.profile" : "share.call.person")
        case .messageLink: tr("share.call.message")
        case .question: tr("share.cardCta")
        case .game: tr("share.call.game")
        case .invite: tr("share.call.invite")
        case .room: tr("share.call.room")
        }
    }

    /// A picture is read on its own, so it follows the direction of its text and not that of the app.
    @MainActor var direction: LayoutDirection {
        let text = [question, kind == .post ? words : nil, isGame || kind == .messageLink ? call : nil, name].compactMap { $0 }.first ?? ""
        return TextDirection.isRTL(text) ? .rightToLeft : .leftToRight
    }

    /// Nobody reads more than this in a picture, and measuring a long text is slow.
    private static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text.count > 420 ? text.prefix(420).trimmingCharacters(in: .whitespaces) + "…" : text
    }
}
