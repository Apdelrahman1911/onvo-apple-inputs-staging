import Foundation

/// The chat app chosen by the account holder for a one-time code.
enum AgentType: String, CaseIterable, Decodable, Hashable, Sendable {
    case chatgpt, claude, gemini, codex, other
}

/// One connection of an AI agent to this account.
struct AgentAccess: Decodable, Sendable, Hashable, Identifiable {
    /// How the agent got in. A `pair` link is waiting for its agent.
    enum Channel: String, Sendable, Decodable { case key, oauth, pair }

    let id: String
    let label: String
    let agentType: AgentType?
    /// The only project it may touch. Nil without that limit.
    let gameId: String?
    let scopes: [String]
    let createdAt: Date?
    /// Nil for access without an end.
    let expiresAt: Date?
    /// Nil for a token of the older kind.
    let channel: Channel?
    /// May do everything, now and with permissions added later.
    let accountWide: Bool
    let pendingUntil: Date?
    /// The newest build of its project.
    let latestVersion: Int?
    let lastUsedAt: Date?
    /// The login it came from is over, so it stopped working.
    let sessionEnded: Bool

    private enum CodingKeys: String, CodingKey {
        case id, label, agentType, gameId, scopes, createdAt, expiresAt, channel, accountWide, pendingUntil
        case latestVersion, lastUsedAt, sessionEnded
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        agentType = c.read(.agentType)
        gameId = c.readText(.gameId)
        scopes = c.readList(.scopes)
        createdAt = c.readDate(.createdAt)
        expiresAt = c.readDate(.expiresAt)
        channel = c.read(.channel)
        accountWide = c.read(.accountWide, or: false)
        pendingUntil = c.readDate(.pendingUntil)
        latestVersion = c.read(.latestVersion)
        lastUsedAt = c.readDate(.lastUsedAt)
        sessionEnded = c.read(.sessionEnded, or: false)
    }

    func isConnected(at now: Date = Date()) -> Bool {
        !sessionEnded && channel != .pair && expiresAt.map { $0 > now } ?? true
    }

    /// Its link can still be used, once.
    func isPending(at now: Date = Date()) -> Bool {
        !sessionEnded && channel == .pair && (pendingUntil ?? .distantPast) > now && (expiresAt ?? .distantFuture) > now
    }

    /// The same access for a new link. Never more than the old one had.
    func renewedConsent(at now: Date = Date()) -> AgentConsent {
        let left = expiresAt.map { date in
            min(max(Int(date.timeIntervalSince(now)), GameLimits.agentLifetime.lowerBound), GameLimits.agentLifetime.upperBound)
        }
        return accountWide ? .full(expiresIn: left) : .custom(scopes: scopes, game: gameId, expiresIn: left)
    }
}

/// What a person allows an agent. Without `expiresIn` the access lasts until it is removed.
enum AgentConsent: Encodable, Sendable, Hashable {
    case full(expiresIn: Int? = nil)
    /// Permissions bound to a game need `game`.
    case custom(scopes: [String], game: String? = nil, expiresIn: Int? = nil)

    private enum CodingKeys: String, CodingKey {
        case access, scopes, game = "game_id", expiresIn = "expires_in"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .full(let expiresIn):
            try c.encode("full", forKey: .access)
            try c.encodeIfPresent(expiresIn, forKey: .expiresIn)
        case .custom(let scopes, let game, let expiresIn):
            try c.encode("custom", forKey: .access)
            try c.encode(scopes, forKey: .scopes)
            try c.encodeIfPresent(game, forKey: .game)
            try c.encodeIfPresent(expiresIn, forKey: .expiresIn)
        }
    }
}

/// A link that connects one agent, once. Treat the ticket like a password: never log it,
/// store it or put it into a chat by itself.
struct AgentLink: Decodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let id: String
    let ticket: String
    let pendingUntil: Date?

    private enum CodingKeys: String, CodingKey { case id, ticket, pendingUntil }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ticket = try c.decode(String.self, forKey: .ticket)
        pendingUntil = c.readDate(.pendingUntil)
    }

    var description: String { "AgentLink" }
    var debugDescription: String { description }
    var customMirror: Mirror {
        Mirror(self, children: ["id": id, "ticket": "[redacted]", "pendingUntil": pendingUntil as Any], displayStyle: .struct)
    }
}

/// An app that waits for approval in the authorize screen.
struct AgentRequest: Decodable, Sendable, Hashable {
    let name: String
    /// The host that receives the answer.
    let destination: String
    /// The app runs on the person's own computer.
    let local: Bool
}
