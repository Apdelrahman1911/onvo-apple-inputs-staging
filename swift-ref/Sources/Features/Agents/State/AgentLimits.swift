import Foundation

/// Access put together by hand.
struct AgentLimits: Equatable, Sendable {
    /// What the permissions are for.
    enum Target: Hashable, Sendable {
        case account
        case mine(String?)
        case new(String)
        /// A game of somebody else in the Store. Nil until it is found.
        case published(String?, isOnline: Bool)
    }

    enum Problem: Equatable { case id, idExists, noGame, noScope, unconfirmed }

    private(set) var target: Target
    private(set) var scopes: Set<String>
    /// Off again after every change, so nobody confirms what they have not seen.
    var isConfirmed = false
    var life = AgentLife.none

    init(_ target: Target, _ catalog: AgentPermissions) {
        self.target = target
        scopes = []
        reset(catalog)
    }

    /// A fresh project gets an ID that nobody else has.
    static func newID(_ number: UInt32 = .random(in: .min ... .max)) -> String { String(format: "game-%08x", number) }

    mutating func aim(at next: Target, _ catalog: AgentPermissions) {
        let isSameKind = next.kind == target.kind
        target = next
        isConfirmed = false
        if isSameKind { scopes.formIntersection(offered(catalog).map(\.id)) } else { reset(catalog) }
    }

    private mutating func reset(_ catalog: AgentPermissions) { apply(presets[0], catalog) }

    // MARK: Permissions

    func offered(_ catalog: AgentPermissions) -> [AgentPermission] {
        catalog.permissions.filter { permission in
            // A rule this version does not know is not for it to give away.
            guard let binding = permission.binding else { return false }
            switch target {
            case .account:
                return binding == .account || (binding == .optional && permission.category == "library")
            case .mine:
                return binding != .account && permission.id != "games:register"
            case .new:
                return binding != .account
            case .published(_, let isOnline):
                return binding != .account && permission.player && (isOnline || permission.category != "rooms")
            }
        }
    }

    func groups(_ catalog: AgentPermissions, matching query: String = "", language: String) -> [(category: String, permissions: [AgentPermission])] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = offered(catalog).filter { permission in
            words.isEmpty || permission.id.localizedCaseInsensitiveContains(words)
                || permission.title.text(in: language).localizedStandardContains(words)
                || permission.description.text(in: language).localizedStandardContains(words)
                || permission.actions.contains { $0.name.localizedCaseInsensitiveContains(words) }
        }
        var order: [String] = []
        for permission in found where !order.contains(permission.category) { order.append(permission.category) }
        return order.map { category in (category, found.filter { $0.category == category }) }
    }

    mutating func toggle(_ scope: String) {
        if scopes.remove(scope) == nil { scopes.insert(scope) }
        isConfirmed = false
    }

    // MARK: Presets

    enum Preset: String, CaseIterable, Hashable { case people = "account", community, build, review, release }

    var presets: [Preset] {
        switch target {
        case .account: [.people, .community]
        case .mine, .new: [.build, .review, .release]
        case .published: [.review]
        }
    }

    private func scopes(of preset: Preset, _ catalog: AgentPermissions) -> Set<String> {
        Set(catalog.templates[preset.rawValue] ?? []).intersection(offered(catalog).map(\.id))
    }

    mutating func apply(_ preset: Preset, _ catalog: AgentPermissions) {
        scopes = scopes(of: preset, catalog)
        isConfirmed = false
    }

    /// Nil once something was changed by hand.
    func preset(_ catalog: AgentPermissions) -> Preset? { presets.first { scopes(of: $0, catalog) == scopes && !scopes.isEmpty } }

    // MARK: Result

    func isSensitive(_ catalog: AgentPermissions) -> Bool { catalog.permissions.contains { scopes.contains($0.id) && $0.sensitive } }

    /// The new project has to exist before the key can do anything.
    var needsRegistration: Bool {
        if case .new = target { return !scopes.contains("games:register") }
        return false
    }

    /// `mine` are the projects that exist already.
    func problem(_ catalog: AgentPermissions, mine: Set<String> = []) -> Problem? {
        switch target {
        case .account: break
        case .mine(let id): if id == nil { return .noGame }
        case .published(let id, _): if id == nil { return .noGame }
        case .new(let id):
            if mine.contains(id) { return .idExists }
            if !GameID.isValid(id) || ["mine", "library"].contains(id) { return .id }
        }
        if scopes.isEmpty { return .noScope }
        return isSensitive(catalog) && !isConfirmed ? .unconfirmed : nil
    }

    func canApply(_ catalog: AgentPermissions, mine: Set<String> = []) -> Bool { problem(catalog, mine: mine) == nil }

    func consent(_ catalog: AgentPermissions) -> AgentConsent {
        .custom(scopes: catalog.permissions.map(\.id).filter(scopes.contains), game: target.game, expiresIn: life.seconds)
    }

    /// An ID, or the address of a game page.
    static func game(in text: String, site: URL = OnvoConfig.webBaseURL) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if GameID.isValid(text) { return text }
        let address = text.contains("://") ? text : "https://" + text
        guard let parts = URLComponents(string: address), let host = parts.host,
              host == site.host || host == "www." + (site.host ?? "") else { return nil }
        let path = parts.path.split(separator: "/").map(String.init)
        guard path.count == 2, path[0] == "games", GameID.isValid(path[1]), !["mine", "library"].contains(path[1]) else { return nil }
        return path[1]
    }
}

extension AgentLimits.Target {
    enum Kind: Hashable { case account, mine, new, published }

    var kind: Kind {
        switch self {
        case .account: .account
        case .mine: .mine
        case .new: .new
        case .published: .published
        }
    }

    var game: String? {
        switch self {
        case .account: nil
        case .mine(let id), .published(let id, _): id
        case .new(let id): id
        }
    }
}
