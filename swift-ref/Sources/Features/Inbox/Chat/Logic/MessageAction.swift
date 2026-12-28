import Foundation

/// What can be done with a message, in the order of its menu.
enum MessageAction: Hashable, Sendable {
    case react(String)
    case reply, createRoom, copy, edit, report, unsend
    // For a message that did not go out.
    case retry, discard

    /// Everything but the reactions. Those are a row of their own.
    /// - Parameters:
    ///   - isOpen: the viewer may write in this chat.
    ///   - isKept: the server keeps the messages, so they can be changed and reported by themselves. Those of a room are gone with it.
    ///   - canPlay: the message invites to a game in its current release.
    static func menu(for line: ChatLine, isOpen: Bool, isGroup: Bool, isKept: Bool = true, canPlay: Bool) -> [MessageAction] {
        let message = line.message
        guard !message.removed else { return [] }
        let hasText = !(message.body ?? "").allSatisfy(\.isWhitespace)
        switch line.delivery {
        case .sending:
            return hasText ? [.copy] : []
        case .waiting, .failed:
            return [.retry] + (hasText ? [.copy] : []) + [.edit, .discard]
        case .sent, .read, nil:
            var actions: [MessageAction] = []
            if isOpen { actions.append(.reply) }
            if isOpen, canPlay { actions.append(.createRoom) }
            if hasText { actions.append(.copy) }
            guard isKept else { return actions }
            if line.isMine {
                if isOpen, hasText { actions.append(.edit) }
                actions.append(.unsend)
            } else if isGroup {
                actions.append(.report)
            }
            return actions
        }
    }

    static func canReact(to line: ChatLine, isOpen: Bool) -> Bool { isOpen && line.isSettled && !line.message.removed }
}

extension ChatQuote {
    /// - Parameter author: whoever wrote the message.
    init(_ message: ChatMessage, author: Author?) {
        self.init(id: message.id, senderId: message.senderId, author: author?.name, body: message.body, title: message.game?.title)
    }
}
