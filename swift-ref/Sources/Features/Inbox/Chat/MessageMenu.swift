import SwiftUI

extension MessageAction {
    @MainActor
    func title(for message: ChatMessage, author: Author?) -> String {
        switch self {
        case .react(let emoji): emoji
        case .reply: tr("inbox.reply")
        case .createRoom: tr("invite.chat.createRoom")
        case .copy: tr("inbox.message.copy")
        case .edit: tr("inbox.message.edit")
        case .report: tr("inbox.message.reportPerson", ["username": author?.username ?? tr("inbox.someone")])
        case .unsend: tr("sent.unsend")
        case .retry: tr("dm.retry")
        case .discard: tr("inbox.message.discard")
        }
    }

    var icon: OnvoIcon {
        switch self {
        case .react, .reply: .reply
        case .createRoom: .door
        case .copy: .copy
        case .edit: .pencil
        case .report: .flag
        case .unsend, .discard: .trash
        case .retry: .refresh
        }
    }

    var isDestructive: Bool { self == .unsend || self == .discard }
}

/// What a long press on a message offers.
struct MessageMenu: View {
    let actions: [MessageAction]
    let canReact: Bool
    let message: ChatMessage
    let author: Author?
    let perform: (MessageAction) -> Void

    var body: some View {
        if canReact {
            ControlGroup {
                ForEach(ChatEmoji.allCases, id: \.self) { emoji in
                    Toggle(isOn: Binding { message.myReaction == emoji.rawValue } set: { _ in perform(.react(emoji.rawValue)) }) {
                        Label { Text(verbatim: emoji.rawValue) } icon: { Image(uiImage: EmojiPicture.image(emoji.rawValue)) }
                    }
                }
            }
            .controlGroupStyle(.palette)
            // A toggle keeps a menu open. One reaction is all that somebody wants here.
            .menuActionDismissBehavior(.enabled)
        }
        ForEach(actions, id: \.self) { action in
            if action.isDestructive {
                DangerButton(action.title(for: message, author: author), onvo: action.icon) { perform(action) }
            } else {
                Button { perform(action) } label: { Label(action.title(for: message, author: author), onvo: action.icon) }
            }
        }
    }
}

/// System menus only take pictures in their row of small buttons.
@MainActor
private enum EmojiPicture {
    private static var images: [String: UIImage] = [:]

    static func image(_ emoji: String) -> UIImage {
        if let image = images[emoji] { return image }
        let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 24)])
        let size = text.size()
        let image = UIGraphicsImageRenderer(size: size).image { _ in text.draw(at: .zero) }.withRenderingMode(.alwaysOriginal)
        images[emoji] = image
        return image
    }
}
