import SwiftUI

/// Leaving: signing out here or everywhere, and closing the account.
@MainActor
struct AccountExit: DynamicProperty {
    @Environment(AppModel.self) private var app
    @Environment(ToastCenter.self) private var toasts

    var isInRoom: Bool { app.play.session?.room != nil }

    /// Always ends the login on this device. The app says so when the server could not be told.
    func signOut(everywhere: Bool = false) async { await app.signOut(everywhere: everywhere) }

    /// The server ends all sessions with it. Afterwards the app goes on as a guest.
    func close(_ action: SettingsAPI.AccountAction) async -> Bool {
        guard NetworkStatus.shared.isOnline else {
            toasts.error(tr("settings.save.offline"))
            return false
        }
        guard await OwnerCheck.confirm() else { return false }
        app.play.close()
        do {
            try await app.api.settings.deleteAccount(action: action)
        } catch {
            toasts.error(SettingsActions.text(for: error, otherwise: "settings.account.actionError") ?? tr("settings.account.actionError"))
            return false
        }
        await app.accountClosed()
        toasts.success(tr(action == .delete ? "settings.close.deleted" : "settings.close.deactivated"))
        return true
    }
}
