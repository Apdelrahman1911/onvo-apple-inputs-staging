import Foundation

/// The private machine that builds this account's games, and the AI that is signed in on it.
///
/// The chats are not here: `BuildDesk` has them, over MindWire's own protocol.
struct BuilderAPI: Sendable {
    let client: APIClient

    func machine() async throws -> BuildMachine {
        try await client.request(.get("build/machine"))
    }

    /// Answers at once. The machine is ready some minutes later. Also repairs one that failed,
    /// and changes to another AI.
    func prepare(_ agent: String) async throws -> BuildMachine {
        try await client.request(.post("build/machine", body: ["agent": agent]))
    }

    /// Takes the chats and the source files along. Games and their versions stay.
    func removeMachine() async throws {
        try await client.send(.delete("build/machine"))
    }

    // MARK: Signing in. The machine may have to wake up first.

    func signIn() async throws -> BuildSignIn {
        try await client.request(Endpoint.get("build/machine/sign-in").slow())
    }

    func begin(_ method: String) async throws -> BuildSignIn.Step {
        try await client.request(Endpoint.post("build/machine/sign-in", body: ["method": method]).slow())
    }

    /// Without values it only asks whether the provider has confirmed the sign-in.
    func step(_ flow: String?, values: [String: String]? = nil) async throws -> BuildSignIn.Step {
        struct Body: Encodable { let flow: String?; let values: [String: String]? }
        return try await client.request(Endpoint.post("build/machine/sign-in/step", body: Body(flow: flow, values: values)).slow())
    }

    func signOut() async throws {
        try await client.send(Endpoint.delete("build/machine/sign-in").slow())
    }
}

struct BuildMachine: Decodable, Equatable, Sendable {
    enum State: String, Decodable, Sendable { case missing = "none", preparing, ready, failed }
    /// What happens while the machine is prepared, in this order.
    enum Step: String, Decodable, Sendable, CaseIterable { case machine, tools, agent }
    struct Agent: Decodable, Equatable, Sendable, Identifiable { let id: String; let name: String }

    let state: State
    let step: Step?
    let agent: String?
    /// Whether that AI is signed in to the creator's own account.
    let connected: Bool
    let agents: [Agent]

    var name: String { agents.first { $0.id == agent }?.name ?? "" }
}

struct BuildSignIn: Decodable, Equatable, Sendable {
    struct Field: Decodable, Equatable, Sendable, Identifiable {
        struct Option: Decodable, Equatable, Sendable { let value: String; let label: String }

        let key: String
        let label: String
        let type: String
        let required: Bool?
        let placeholder: String?
        let help: String?
        let options: [Option]?

        var id: String { key }
        var isSecret: Bool { type == "secret" }
    }

    struct Method: Decodable, Equatable, Sendable, Identifiable {
        let id: String
        let label: String
        /// Opens the provider's own page. Other methods only have fields.
        let interactive: Bool
        let fields: [Field]
    }

    struct Step: Decodable, Equatable, Sendable {
        enum Status: String, Decodable, Sendable { case needsInput = "needs_input", pending, complete }

        let status: Status
        let flow: String?
        let url: String?
        let code: String?
        let fields: [Field]?

        /// The page to sign in on. The address comes from a machine, so nothing but the web is opened.
        var page: URL? { url.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil } }

        /// Later answers may leave out the page and the code, which have to stay on the screen.
        func after(_ last: Step?) -> Step {
            Step(status: status, flow: flow ?? last?.flow, url: url ?? last?.url, code: code ?? last?.code, fields: fields ?? last?.fields)
        }
    }

    let connected: Bool
    let methods: [Method]
}

extension APIError {
    /// A build chat can not start before an AI is signed in on the machine.
    var needsBuilder: Bool {
        guard httpStatus == 409, case .string("connect")? = details?["reason"] else { return false }
        return true
    }
}
