import Foundation
import MindwireChatCore

/// Where the build chats come from: the server, or the recorded ones of demo mode.
protocol BuildService: Sendable {
    func sessions() async throws -> [BuildSession]
    func create(title: String, basedOn game: String?) async throws -> BuildSession
    func rename(_ id: String, to title: String) async throws
    func delete(_ id: String) async throws
    /// The person has seen the newest version.
    func seen(_ id: String) async throws
    @MainActor func chat(for session: BuildSession) -> ChatSession
}

/// `/build/sessions` lists and makes chats. Everything inside one chat is the MindWire protocol,
/// which the server passes on to the agent of that project under `/build/sessions/<id>/agent`.
struct LiveBuildService: BuildService {
    let client: APIClient
    /// A stream stays open while the AI works. The usual limits of a request would cut it off.
    private static let streams = URLSession(configuration: APIClient.sessionConfiguration(idle: 120, whole: 6 * 3600))

    func sessions() async throws -> [BuildSession] {
        let page: Page<Readable<BuildSession>> = try await client.request(.get("build/sessions", query: ["limit": "100"]))
        return page.items.compactMap(\.value)
    }

    func create(title: String, basedOn game: String?) async throws -> BuildSession {
        struct Body: Encodable { let title: String; let reference: String? }
        return try await client.request(.post("build/sessions", body: Body(title: title, reference: game)))
    }

    func rename(_ id: String, to title: String) async throws {
        try await client.send(.patch("build/sessions/\(id)", body: ["title": title]))
    }

    func delete(_ id: String) async throws { try await client.send(.delete("build/sessions/\(id)")) }

    func seen(_ id: String) async throws { try await client.send(.post("build/sessions/\(id)/seen")) }

    @MainActor
    func chat(for session: BuildSession) -> ChatSession {
        let address = client.baseURL.appendingPathComponent("build/sessions").appendingPathComponent(session.id)
            .appendingPathComponent("agent")
        // The server chooses the agent and the folder. Nothing the app says could change them.
        let transport = MindwireTransport(baseURL: address, agent: "", session: Self.streams) { [client] refresh in
            try await client.bearer(refresh: refresh)
        }
        return ChatSession(id: session.id, transport: transport)
    }
}
