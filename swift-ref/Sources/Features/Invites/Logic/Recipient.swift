import Foundation

/// Somebody, or a group, to send something to.
struct Recipient: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case person(Author)
        case group(name: String, members: Int, avatars: [String])
    }

    let id: ChatID
    let kind: Kind

    init(_ person: Author) {
        id = .direct(person.id)
        kind = .person(person)
    }

    init(_ group: GroupChat) {
        id = group.chat
        kind = .group(name: group.name, members: group.count, avatars: group.avatarUrls)
    }

    var name: String {
        switch kind {
        case .person(let person): person.name
        case .group(let name, _, _): name
        }
    }

    /// Chats by latest message, then people the person may know. Nobody appears twice.
    static func suggested(groups: [GroupChat], chats: [DirectChat], people: [Author], me: String?) -> [Recipient] {
        let recent = groups.map { (Recipient($0), $0.updatedAt ?? $0.lastMessage?.createdAt ?? .distantPast) }
            + chats.map { (Recipient($0.peer), $0.lastMessage.createdAt) }
        // Equal dates keep the order of the server.
        let sorted = recent.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map(\.element.0)
        return unique(sorted + people.map(Recipient.init), me: me)
    }

    /// Groups with this name first, then people.
    static func matches(_ query: String, groups: [GroupChat], people: [Author], me: String?) -> [Recipient] {
        unique(groups.filter { $0.name.localizedStandardContains(query) }.map(Recipient.init) + people.map(Recipient.init), me: me)
    }

    private static func unique(_ list: [Recipient], me: String?) -> [Recipient] {
        var seen: Set<ChatID> = []
        return list.filter { recipient in
            if case .person(let person) = recipient.kind, person.id == me || person.isGuest || person.username.isEmpty { return false }
            return seen.insert(recipient.id).inserted
        }
    }

    /// What to look for, or nil when the text is too short for a search on the server.
    static func query(_ text: String) -> String? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("@") { text.removeFirst() }
        return text.isEmpty ? nil : text
    }
}
