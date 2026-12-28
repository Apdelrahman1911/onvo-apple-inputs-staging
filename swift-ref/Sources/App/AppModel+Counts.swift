import Foundation

/// The numbers of the badges. There is one set of them, in `status.counts`: the tabs, Home and the
/// app icon show the same. They come from the live connection, and from the status while there is
/// none. Without a network the last known ones stay.
extension AppModel {
    /// The only way to change the status, so the icon always follows.
    func show(_ new: Status?) {
        status = new
        showIconBadge()
    }

    /// A push sets the icon to 1, because the server does not know the number.
    func showIconBadge() {
        PushPermission.showBadge(status?.counts.iconBadge ?? 0)
    }

    func refreshStatus() async {
        guard isMember else { return }
        let (visit, asked) = (visit.id, countsClock.asks())
        guard let answer = try? await api.auth.freshStatus(), visit == self.visit.id, isMember else {
            return showIconBadge()
        }
        let isFirst = status == nil
        show(countsClock.merge(answer, askedAt: asked, shown: status))
        // The app started without a network, and only now it is known who this is.
        if isFirst { await memberArrived() }
    }

    func followCounts() {
        counting?.cancel()
        let live = session.live
        counting = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in
                    for await counts in live.countUpdates() { self?.take(counts) }
                }
                // An older server, or no connection for a while: then somebody has to ask.
                group.addTask { @MainActor in
                    for await topics in live.changes(of: .all) where topics == .all && !live.isConnected {
                        await self?.refreshStatus()
                    }
                }
            }
        }
    }

    private func take(_ counts: AccountCounts) {
        countsClock.changed()
        guard var new = status else {
            Task { await refreshStatus() }
            return
        }
        new.counts.take(counts)
        if new != status { show(new) }
    }

    private func change(_ edit: (inout Status.Counts) -> Void) {
        guard var new = status else { return }
        edit(&new.counts)
        guard new != status else { return }
        countsClock.changed()
        show(new)
    }

    /// The list of notifications is on screen. The server counts them as seen when it is read,
    /// which needs a network.
    func markNotificationsSeen() {
        if NetworkStatus.shared.isOnline { change { $0.unreadNotifications = 0 } }
    }

    func updateRequestCount(_ count: Int) { change { $0.pendingFollowRequests = count } }

    /// Something was read or answered here. The live connection tells the new numbers by itself.
    func countsMayHaveChanged() {
        if !session.live.isConnected { Task { await refreshStatus() } }
    }
}
