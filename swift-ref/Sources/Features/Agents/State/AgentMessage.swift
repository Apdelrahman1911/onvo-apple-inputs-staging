import Foundation

/// Enough to replace an unused code atomically. Never retain the code or the message for reuse.
struct PendingAgentRequest: Sendable {
    let id: String
    let until: Date
    let consent: AgentConsent
    let agentType: AgentType?

    init(_ message: AgentMessage, consent: AgentConsent, agentType: AgentType?) {
        id = message.link
        until = message.until
        self.consent = consent
        self.agentType = agentType
    }

    init?(_ access: AgentAccess, now: Date) {
        guard access.isPending(at: now), let end = access.pendingUntil else { return nil }
        id = access.id
        until = end
        consent = access.renewedConsent(at: now)
        agentType = access.agentType
    }
}

/// The text a person hands to an agent. It holds the ticket, so it lives in memory only and
/// does not describe itself: not in a log, a crash report or a debugger.
struct AgentMessage: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let link: String
    let text: String
    let until: Date

    var description: String { "AgentMessage" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }

    init?(_ link: AgentLink, now: Date, api: URL = OnvoConfig.apiBaseURL, brief: String? = nil) {
        guard let message = AgentWords.pairing(link, api: api, brief: brief) else { return nil }
        self.link = link.id
        text = message
        // The server's word counts. Ten minutes is what it gives a link.
        until = link.pendingUntil ?? now.addingTimeInterval(600)
        guard until > now else { return nil }
    }
}

/// What agents read. Always English, whatever the language of the app, and the same as on the web.
enum AgentWords {
    static let rules = "Read https://onvo.me/llms.txt before acting. Use only the access I granted and do only what I request."

    static func pairing(_ link: AgentLink, api: URL = OnvoConfig.apiBaseURL, brief: String? = nil) -> String? {
        guard !link.ticket.isEmpty, !link.ticket.contains(where: \.isWhitespace) else { return nil }
        let endpoint = api.appendingPathComponent("mcp/pair").absoluteString
        let task = brief?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return """
        Connect to ONVO using this one-time token.
        \(link.ticket)
        Instructions: https://onvo.me/llms.txt
        POST {"ticket":"<token>"} once as JSON to \(endpoint). Save data.key privately. Verify with GET data.actions using Authorization: Bearer <data.key>.
        Keep credentials out of replies, logs and files.
        \(task.isEmpty ? "Confirm the connection and stop." : task)
        """
    }

    /// For an agent that is connected already. The idea stays in the language of the person.
    static func start(_ idea: String) -> String {
        "Use your ONVO connection. " + rules + "\n\n" + idea
    }
}
