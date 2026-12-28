import Foundation

struct CrewAPI: Sendable {
    let client: APIClient

    func read() async throws -> Crew { try await client.request(.get("crew")) }

    /// Starts the crew, or changes its look. 403 without Creator.
    func set(crown: Bool? = nil, square: Bool? = nil) async throws -> Crew {
        struct Look: Encodable { let crown: Bool?; let square: Bool? }
        return try await client.request(.put("crew", body: Look(crown: crown, square: square)))
    }

    /// Everybody in it is out.
    func end() async throws { try await client.send(.delete("crew")) }

    /// - Returns: the person as they are now, with the badge of their plan if they have one.
    func invite(_ person: String) async throws -> Author { try await client.request(.post("crew/invites", body: ["user": person])) }

    /// Out of the crew, or no longer invited.
    func remove(_ person: String) async throws { try await client.send(.delete("crew/people/\(person)")) }

    /// Accepts an invitation. 403 without Plus.
    func join(_ leader: String) async throws { try await client.send(.put("crew/membership", body: ["owner_id": try leader.wireID()])) }

    func leave() async throws { try await client.send(.delete("crew/membership")) }

    func decline(_ leader: String) async throws { try await client.send(.delete("crew/invitations/\(leader)")) }
}
