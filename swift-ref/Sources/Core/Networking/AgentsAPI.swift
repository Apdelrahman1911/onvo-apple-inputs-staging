import Foundation

/// AI agents that work for this account.
struct AgentsAPI: Sendable {
    let client: APIClient

    /// Everything that can be allowed, with titles in both languages.
    func permissions() async throws -> AgentPermissions {
        try await client.request(.get("permissions", cache: true))
    }

    /// Also the links that wait for their agent, and access that ended with its login.
    func connections(game: String? = nil) async throws -> [AgentAccess] {
        try await client.request(.get("mcp/tokens", query: ["game": game]), as: [Readable<AgentAccess>].self)
            .compactMap(\.value)
    }

    /// Makes a link for one agent. `replacing` is an unused link that it takes the place of,
    /// with exactly the same access: see `AgentAccess.renewedConsent`.
    func createLink(_ consent: AgentConsent, replacing pending: String? = nil, agentType: AgentType? = nil) async throws -> AgentLink {
        try await client.request(.post("mcp/links", body: consent, query: [
            "replace_pending": pending, "agent_type": agentType?.rawValue,
        ]))
    }

    /// `onlyPending` leaves the access alone when an agent used the link in the meantime.
    func revoke(_ id: String, onlyPending: Bool = false) async throws {
        try await client.send(.delete("mcp/tokens/\(id)", query: ["pending": onlyPending ? "1" : nil]))
    }

    // MARK: Approving an app that asks

    func request(_ id: String) async throws -> AgentRequest {
        try await client.request(.get("mcp/requests/\(id)"))
    }

    /// Nil refuses. Returns the address that brings the person back to the app.
    func answer(_ id: String, _ consent: AgentConsent?) async throws -> URL {
        struct Body: Encodable { let allow: Bool; let consent: AgentConsent? }
        struct Answer: Decodable { let redirect: URL }
        let answer: Answer = try await client.request(.post("mcp/requests/\(id)", body: Body(allow: consent != nil, consent: consent)))
        return answer.redirect
    }
}
