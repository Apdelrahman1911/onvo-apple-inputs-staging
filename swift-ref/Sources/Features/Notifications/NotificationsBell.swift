import SwiftUI

/// The way to the notifications from a navigation bar. Holding it offers to mark all as read.
///
/// The menu is the button itself: a bar drops a context menu that is put on one of its buttons.
struct NotificationsBell<Label: View>: View {
    /// Gets the number of what is new.
    @ViewBuilder let label: (Int) -> Label

    @Environment(AppModel.self) private var app

    private var count: Int { app.status?.counts.notificationBadge ?? 0 }

    var body: some View {
        Group {
            if app.isMember {
                Menu {
                    Button(action: markAll) { SwiftUI.Label(tr("alerts.markAll"), onvo: .checkDouble) }
                } label: {
                    label(count)
                } primaryAction: {
                    app.router.open(Route.notifications)
                }
            } else {
                Button { app.router.asMember(.notifications) { [router = app.router] in router.open(Route.notifications) } } label: {
                    label(count)
                }
            }
        }
        .accessibilityLabel(tr("notif.title"))
        .accessibilityValue(count > 0 ? OnvoFormat.grouped(count) : "")
    }

    private func markAll() {
        Haptics.play(.tap)
        Task {
            do {
                try await app.api.notifications.readAll()
                app.markNotificationsSeen()
            } catch {
                if APIError.shown(error) != nil { app.toasts.error(tr("settings.account.actionError")) }
            }
        }
    }
}
