import Foundation

/// What the pages of a chat ask it.
extension ChatModel {
    var isEmpty: Bool { lines.isEmpty }
    var name: String { person?.name ?? group?.name ?? "" }
    var isDirect: Bool { if case .direct = chat { true } else { false } }
    /// Replies, reactions and edits need an open chat.
    var isOpen: Bool { isKnown && lock == nil }
    var isOwner: Bool { group != nil && group?.ownerId == viewer }

    /// The people a name can stand for: everybody in the group, or the other person.
    var others: [Author] {
        if let group { return group.members.filter { $0.id != viewer } }
        return person.map { [$0] } ?? []
    }

    /// Whose names are links.
    var present: Set<String> {
        var ids = Set((group?.members ?? others).map(\.id))
        if let viewer { ids.insert(viewer) }
        return ids
    }

    func author(of message: ChatMessage) -> Author? {
        message.author ?? group?.members.first { $0.id == message.senderId } ?? (isDirect ? person : nil)
    }

    /// How many messages from others came after this line.
    func newer(than line: String?) -> Int {
        guard let line, let index = lines.firstIndex(where: { $0.id == line }) else { return 0 }
        return lines[(index + 1)...].filter { !$0.isMine && !$0.message.removed }.count
    }
}
