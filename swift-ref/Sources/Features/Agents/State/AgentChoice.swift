import Foundation

/// How long an agent keeps its access.
enum AgentLife: String, CaseIterable, Hashable, Sendable {
    case none, hour, day, week

    var seconds: Int? {
        switch self {
        case .none: nil
        case .hour: 3600
        case .day: 86_400
        case .week: 604_800
        }
    }
}

/// The short choice of what an agent may do.
struct AgentChoice: Equatable, Sendable {
    enum Kind: String, CaseIterable, Hashable, Sendable { case full, game, read, custom }

    var kind = Kind.full
    /// For `game`.
    var game: String?
    /// For `custom`, as the editor left it.
    var limits: AgentLimits?
    var life = AgentLife.none

    /// Nil while something is missing: the game, the limits or the list of permissions.
    func consent(_ catalog: AgentPermissions?) -> AgentConsent? {
        switch kind {
        case .full:
            return .full(expiresIn: life.seconds)
        case .game:
            guard let game, let scopes = catalog.map(Self.building), !scopes.isEmpty else { return nil }
            return .custom(scopes: scopes, game: game, expiresIn: life.seconds)
        case .read:
            guard let scopes = catalog.map(Self.reading), !scopes.isEmpty else { return nil }
            return .custom(scopes: scopes, expiresIn: life.seconds)
        case .custom:
            guard let limits, let catalog, limits.canApply(catalog) else { return nil }
            return limits.consent(catalog)
        }
    }

    /// Everything to edit one existing game and upload private builds of it.
    static func building(_ catalog: AgentPermissions) -> [String] {
        catalog.permissions(in: "build")
            .filter { $0.id != "games:register" && !$0.sensitive && $0.binding != nil && $0.binding != .account }.map(\.id)
    }

    static func reading(_ catalog: AgentPermissions) -> [String] {
        catalog.permissions(in: "account").filter { $0.readOnly && !$0.sensitive && $0.binding != nil && $0.binding != .game }.map(\.id)
    }
}
