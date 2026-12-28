import Foundation

/// Private groups of up to 32 people.
struct GroupsAPI: ChatRoutes {
    let client: APIClient
    let root = "groups"

    func list(cursor: String? = nil, onlyGames: Bool = false, limit: Int = 30) async throws -> Page<GroupChat> {
        try await client.page(Self.list(cursor, onlyGames: onlyGames, limit: limit))
    }

    func listSource(onlyGames: Bool = false) -> PageSource<GroupChat> {
        .pages(client) { Self.list($0, onlyGames: onlyGames) }
    }

    /// The row of one shared game, for a push message about an invitation in a group.
    func gameShare(messageId: String) async throws -> GroupChat? {
        let page: Page<GroupChat> = try await client.page(.get("groups", query: ["filter": "games", "message_id": messageId]))
        return page.items.first
    }

    /// `members` are user ids, without the viewer, two at least. People who take no messages
    /// from the viewer make the server refuse the group.
    func create(name: String, members: [String]) async throws -> String {
        struct Body: Encodable { let name: String; let members: [Int] }
        let answer: IdResponse = try await client.request(.post("groups", body: Body(
            name: name.trimmed(to: ChatGroup.maxNameLength), members: try members.map { try $0.wireID() })))
        return answer.id
    }

    /// Pages work as in `DirectAPI.thread`.
    func thread(_ group: String, cursor: String? = nil, anchor: String? = nil, limit: Int = 30) async throws -> GroupThreadPage {
        try await client.fresh(Self.thread(group, cursor: cursor, anchor: anchor, limit: limit))
    }

    func cachedThread(_ group: String) async -> GroupThreadPage? {
        await client.cached(Self.thread(group))
    }

    func send(_ draft: GroupMessageDraft, to group: String) async throws -> SentMessage {
        try await client.request(.post("groups/\(group)/messages", body: draft))
    }

    /// `through` is the newest message that was on screen.
    func markRead(_ group: String, through message: String) async throws {
        try await client.send(.post("groups/\(group)/read", body: ["through": try message.wireID()]))
    }

    /// Only the owner can add people.
    func addMembers(_ members: [String], to group: String) async throws {
        try await client.send(.post("groups/\(group)/members", body: ["members": try members.map { try $0.wireID() }]))
    }

    /// The owner removes others. Everybody can remove themselves, which leaves the group.
    func removeMember(_ user: String, from group: String) async throws {
        try await client.send(.delete("groups/\(group)/members/\(user)"))
    }

    private static func list(_ cursor: String?, onlyGames: Bool, limit: Int = 30) -> Endpoint {
        .get("groups", query: ["cursor": cursor, "limit": String(limit), "filter": onlyGames ? "games" : nil], cache: cursor == nil)
    }

    private static func thread(_ group: String, cursor: String? = nil, anchor: String? = nil, limit: Int = 30) -> Endpoint {
        .get("groups/\(group)/messages", query: ["cursor": cursor, "anchor": anchor, "limit": String(limit)],
             cache: cursor == nil && anchor == nil)
    }
}
