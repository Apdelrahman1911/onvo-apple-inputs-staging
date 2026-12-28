import Foundation

extension ShareItem {
    /// The sentence that goes with the address.
    @MainActor var message: String {
        switch kind {
        case .post: PostShare.text(question: question, answer: text, urlLength: url?.absoluteString.count ?? 0)
        case .profile: author.username.isEmpty ? author.name : "@\(author.username)"
        case .messageLink: tr("inbox.link.text")
        case .question: question ?? ""
        case .game: title ?? ""
        case .invite: tr("invite.message.play")
        case .room: tr("invite.message.room")
        case .story: tr("stories.share.text", ["username": author.username])
        }
    }
}

extension AppModel {
    /// Opens the share sheet for the own profile or the own message link. Without a username there is no address yet,
    /// and the page of the link leads to choosing one.
    func shareMine(_ kind: ShareItem.Kind) {
        guard let user = status?.user, let name = user.username, !name.isEmpty else { return router.present(.myLink) }
        let me = Author(id: user.id, username: name, displayName: user.displayName, avatarUrl: user.avatarUrl, isVerified: user.isVerified)
        router.present(.share(kind == .messageLink ? .messageLink(me) : .profile(me)))
    }
}
