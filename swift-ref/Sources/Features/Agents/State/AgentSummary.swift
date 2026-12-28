import Foundation

/// What a row says about one agent, before it is put into words.
struct AgentSummary: Equatable {
    enum Title: Equatable { case agent, waiting, unused, name(String) }
    enum Access: Equatable { case full, game(String), read, limited }
    enum Activity: Equatable {
        case linkExpires(Date), disconnected, justNow, lastUsed(Date), created(Date), connected
    }

    /// Whose sign stands in front.
    enum Mark: Hashable { case openAI, claude, gemini, key, plug }

    let title: Title
    let access: Access
    let activity: Activity
    let mark: Mark

    init(_ agent: AgentAccess, catalog: AgentPermissions?, now: Date = Date()) {
        let isConnected = agent.isConnected(at: now), isPending = agent.isPending(at: now)
        let isLink = agent.channel == .key || agent.channel == .pair
        if isLink, agent.agentType == nil || agent.agentType == .other {
            title = agent.channel == .key ? .agent : (isPending ? .waiting : .unused)
            mark = .key
        } else {
            title = .name(agent.label)
            mark = Mark(label: agent.label)
        }

        if agent.accountWide {
            access = .full
        } else if let game = agent.gameId {
            access = .game(game)
        } else {
            let known = catalog?.permissions.filter { agent.scopes.contains($0.id) } ?? []
            let isReadOnly = !agent.scopes.isEmpty && known.count == Set(agent.scopes).count && known.allSatisfy(\.readOnly)
            access = isReadOnly ? .read : .limited
        }

        if isPending, let until = agent.pendingUntil {
            activity = .linkExpires(until)
        } else if !isConnected {
            activity = .disconnected
        } else if let used = agent.lastUsedAt {
            activity = now.timeIntervalSince(used) < 60 ? .justNow : .lastUsed(used)
        } else if agent.channel == .key, let created = agent.createdAt {
            activity = .created(created)
        } else {
            activity = .connected
        }
    }
}

extension AgentSummary.Mark {
    /// By the names these apps register with, so that no other name wears their sign.
    init(label: String) {
        switch label.lowercased().trimmingCharacters(in: .whitespaces) {
        case "chatgpt", "codex", "openai codex": self = .openAI
        case "claude", "claude code", "claude-code": self = .claude
        case "gemini", "gemini cli": self = .gemini
        default: self = .plug
        }
    }
}

/// Where an answer to a waiting app may lead. The address comes from outside.
enum AgentReturn {
    private static let hosts: Set<String> = ["claude.ai", "chatgpt.com"]

    static func isKnown(host: String) -> Bool { hosts.contains(host.lowercased()) }

    static func canOpen(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.user == nil && url.port == nil && url.host.map(isKnown) == true
    }
}
