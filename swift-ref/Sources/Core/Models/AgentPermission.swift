import Foundation

/// The server writes these in two languages. English stands in for the others.
struct LocalizedText: Decodable, Sendable, Hashable {
    let en: String
    let ar: String

    func text(in language: String) -> String { language == "ar" ? ar : en }
}

/// One thing an agent can be allowed to do.
struct AgentPermission: Decodable, Sendable, Hashable, Identifiable {
    enum Binding: String, Sendable, Decodable {
        /// Only for one chosen game.
        case game
        /// Always for the account.
        case account
        /// With or without a chosen game.
        case optional
    }

    struct Action: Decodable, Sendable, Hashable, Identifiable {
        let name: String
        let description: String
        let destructive: Bool

        var id: String { name }
    }

    /// `scope` in the API, such as `games:read`.
    let id: String
    let category: String
    /// Nil for a rule this version of the app does not know. Do not offer the permission then.
    let binding: Binding?
    let readOnly: Bool
    let sensitive: Bool
    /// Also makes sense for a game of another creator.
    let player: Bool
    let title: LocalizedText
    let description: LocalizedText
    let actions: [Action]

    private enum CodingKeys: String, CodingKey {
        case id = "scope"
        case category, binding, readOnly, sensitive, player, title, description, actions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        category = try c.decode(String.self, forKey: .category)
        binding = c.read(.binding)
        readOnly = c.read(.readOnly, or: false)
        sensitive = try c.decode(Bool.self, forKey: .sensitive)
        player = c.read(.player, or: false)
        title = try c.decode(LocalizedText.self, forKey: .title)
        description = try c.decode(LocalizedText.self, forKey: .description)
        actions = c.readList(.actions)
    }
}

/// Everything this server can delegate, with ready-made selections such as `build`.
struct AgentPermissions: Decodable, Sendable {
    let permissions: [AgentPermission]
    let templates: [String: [String]]

    private enum CodingKeys: String, CodingKey { case permissions, templates }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        permissions = c.readList(.permissions)
        templates = c.read(.templates, or: [:])
    }

    func permissions(in template: String) -> [AgentPermission] {
        let wanted = Set(templates[template] ?? [])
        return permissions.filter { wanted.contains($0.id) }
    }
}
