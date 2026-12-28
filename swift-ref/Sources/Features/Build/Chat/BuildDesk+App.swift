import Foundation

extension BuildDesk {
    private static var current: BuildDesk?
    private static weak var session: MemberSession?

    /// The desk of whoever is signed in. Another account gets another one, with nothing in it.
    static func of(_ app: AppModel) -> BuildDesk {
        let account = app.isMember ? app.status?.user.id : nil
        if let current, session === app.session, current.account == account { return current }
        current?.end()
        let desk = BuildDesk(service: service(app), account: account)
        session = app.session
        current = desk
        return desk
    }

    /// Building belongs to Creator, and the server answers everybody else as if there was nothing here. Whoever is no Creator
    /// gets the offer and never an error, also when the plan has ended since the last chat.
    func needsCreator(_ membership: MembershipStore, after error: Error? = nil) -> Bool {
        guard !membership.isCreator, NetworkStatus.shared.isOnline else { return false }
        return !isOn || (error as? APIError).map { [403, 404].contains($0.httpStatus) } ?? false
    }

    private static func service(_ app: AppModel) -> any BuildService {
        #if DEBUG
        if DemoMode.isActive { return DemoBuildService() }
        #endif
        return LiveBuildService(client: app.api.client)
    }
}
