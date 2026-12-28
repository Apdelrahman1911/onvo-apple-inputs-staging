import Foundation

/// `GET dms/:user`. Newest message first.
struct DirectThreadPage: Sendable, Equatable {
    let items: [ChatMessage]
    let nextCursor: String?
    let hasMore: Bool
    /// The state of the chat is only on the page without a cursor.
    let state: State?

    struct State: Sendable, Equatable {
        /// Changes with every change of the chat, also with edits and reactions.
        let revision: String
        let muted: Bool
        /// Nil also for a theme that this version of the app does not know.
        var theme: ChatSkin?
        /// Nil when the viewer may write.
        let restriction: ChatRestriction?
        /// The account is gone or suspended. The server says so by leaving `restriction` out.
        let peerUnavailable: Bool
    }
}

/// `GET groups/:id/messages`. Newest message first.
struct GroupThreadPage: Sendable, Equatable {
    let items: [ChatMessage]
    let nextCursor: String?
    let hasMore: Bool
    let revision: String
    let group: ChatGroup
}

struct ChatGroup: Hashable, Sendable, Identifiable {
    /// A group has 32 people at most, its owner included.
    static let maxMembers = 32
    static let maxNameLength = 64

    let id: String
    let name: String
    var muted: Bool
    var theme: ChatSkin?
    /// The only person who may remove others.
    let ownerId: String
    let members: [Author]
}

extension DirectThreadPage: Decodable {
    private enum CodingKeys: String, CodingKey { case items, nextCursor, hasMore, muted, theme, revision, restriction }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decode([Readable<ChatMessage>].self, forKey: .items).compactMap(\.value)
        nextCursor = c.read(.nextCursor)
        hasMore = c.read(.hasMore, or: false)
        guard let revision = c.readID(.revision) else { state = nil; return }
        state = State(revision: revision, muted: c.read(.muted, or: false), theme: c.read(.theme, as: String.self).flatMap(ChatSkin.init),
                      restriction: c.read(.restriction, as: String.self).map { ChatRestriction(rawValue: $0) ?? .other },
                      peerUnavailable: !c.contains(.restriction))
    }
}

extension GroupThreadPage: Decodable {
    private enum CodingKeys: String, CodingKey { case items, nextCursor, hasMore, revision, group }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decode([Readable<ChatMessage>].self, forKey: .items).compactMap(\.value)
        nextCursor = c.read(.nextCursor)
        hasMore = c.read(.hasMore, or: false)
        revision = c.readID(.revision) ?? ""
        group = try c.decode(ChatGroup.self, forKey: .group)
    }
}

extension ChatGroup: Decodable {
    private enum CodingKeys: String, CodingKey { case id, name, muted, theme, ownerId, members }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        name = c.read(.name, or: "")
        muted = c.read(.muted, or: false)
        theme = c.read(.theme, as: String.self).flatMap(ChatSkin.init)
        ownerId = try c.decodeFlexibleID(forKey: .ownerId)
        members = c.readList(.members)
    }
}
