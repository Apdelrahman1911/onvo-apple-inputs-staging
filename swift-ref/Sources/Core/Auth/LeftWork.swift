import Foundation

/// Whose drafts and unsent messages wait on this device after the server ended a login.
///
/// The person did not decide to leave, so nothing they wrote is deleted. It comes back when the
/// same account signs in. When another one does, it goes before that account sees anything.
struct LeftWork: @unchecked Sendable {
    private static let key = "onvo_left_work"
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    var owner: String? {
        get { defaults.string(forKey: Self.key) }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }

    /// Call it with every new login. True when what waits belongs to somebody else.
    func mustGo(for account: String?) -> Bool {
        guard let owner else { return false }
        return owner != account
    }
}
