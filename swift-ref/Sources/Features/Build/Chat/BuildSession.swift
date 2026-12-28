import Foundation

/// One chat with the AI that builds a game, as the server lists it.
struct BuildSession: Decodable, Identifiable, Hashable, Sendable {
    enum State: String, Sendable {
        case working
        /// The AI asked something and goes on after the answer.
        case waiting
        /// A new version nobody has looked at yet.
        case ready
        case failed, idle
    }

    let id: String
    var title: String
    /// The project that this chat works on. A new chat has none before the first version.
    var game: String?
    /// The newest version that came out of this chat.
    var version: Int?
    var state: State
    /// The AI that works in it, such as `codex`. Older servers do not say it.
    var agent: String?
    var updatedAt: String

    init(id: String, title: String, game: String? = nil, version: Int? = nil, state: State = .idle, agent: String? = nil, updatedAt: String) {
        self.id = id
        self.title = title
        self.game = game
        self.version = version
        self.state = state
        self.agent = agent
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey { case id, title, game, version, state, agent, updatedAt }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        game = try values.decodeIfPresent(String.self, forKey: .game)
        version = try values.decodeIfPresent(Int.self, forKey: .version)
        agent = try values.decodeIfPresent(String.self, forKey: .agent)
        // A newer server may know more states.
        state = (try? values.decode(String.self, forKey: .state)).flatMap(State.init) ?? .idle
        updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt) ?? ""
    }

    var updated: Date? { RelativeTime.date(from: updatedAt) }

    /// Counts in the tab bar.
    var needsAttention: Bool { [.working, .waiting, .ready].contains(state) }

    /// The first words of the idea, until the server finds something better.
    static func title(from idea: String) -> String {
        let line = idea.split(whereSeparator: \.isNewline).first.map(String.init) ?? idea
        let words = line.trimmingCharacters(in: .whitespaces)
        guard words.count > 44 else { return words }
        let cut = words.prefix(44)
        return (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "…"
    }
}
