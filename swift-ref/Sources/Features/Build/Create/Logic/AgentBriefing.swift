import Foundation

/// What an AI agent is told about one game. Never contains a key or a one-use link: those only
/// go into the message that connects it.
struct AgentBriefing: Sendable, Equatable {
    /// The project, or the ID that is meant for it.
    let game: String
    /// It exists on the server. Until then the agent has to register it.
    let isRegistered: Bool
    /// What to build, as the person wrote it.
    var text = ""
    /// A Store game to start from.
    var reference: String?

    struct Line: Equatable, Sendable {
        let key: String
        var values: [String: String] = [:]
    }

    /// One game and nothing else of the account: read and edit it, and send private builds.
    /// Sharing and publishing stay with the person.
    func scopes(from template: [String]) -> [String] {
        let all = template.isEmpty ? ["games:read", "games:register", "games:edit", "games:images", "games:stage"] : template
        return isRegistered ? all.filter { $0 != "games:register" } : all
    }

    /// A connected agent that can send builds of this game.
    func canBuild(_ access: AgentAccess, at now: Date = Date()) -> Bool {
        guard access.isConnected(at: now) else { return false }
        if access.accountWide { return true }
        return access.gameId == game && access.scopes.contains("games:stage")
            && (isRegistered || access.scopes.contains("games:register"))
    }

    /// The instructions for an agent with this access, part by part. A line with an empty key
    /// is the person's own text.
    func lines(scopes: Set<String>, isAccountWide: Bool, web: URL, includeConnection: Bool = true) -> [Line] {
        let may: (String) -> Bool = { isAccountWide || scopes.contains($0) }
        var lines: [Line] = []
        // The pairing message already includes the guide and authentication steps.
        if includeConnection {
            lines.append(Line(key: "agents.guide.use"))
            lines.append(Line(key: "agents.guide.read", values: ["url": web.appendingPathComponent("llms.txt").absoluteString]))
        }
        lines.append(Line(key: "agents.guide.only", values: ["id": game]))
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(text.isEmpty ? Line(key: "agents.guide.ask") : Line(key: "", values: ["text": text]))
        if let reference {
            lines.append(Line(key: "agents.guide.reference", values: ["url": web.appendingPathComponent("games/" + reference).absoluteString]))
        }
        if !isRegistered, may("games:register") { lines.append(Line(key: "agents.guide.register")) }
        if isRegistered, may("games:read"), may("games:edit") { lines.append(Line(key: "agents.guide.draft")) }
        if isRegistered, may("games:edit"), may("games:images") { lines.append(Line(key: "agents.guide.cover")) }
        if may("games:stage") { lines.append(Line(key: "agents.guide.stage")) }
        lines.append(Line(key: "agents.guide.private"))
        return lines
    }
}
