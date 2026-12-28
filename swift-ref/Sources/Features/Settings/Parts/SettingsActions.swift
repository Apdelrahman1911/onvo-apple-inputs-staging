import SwiftUI

/// Changing a setting from any screen: at once on the screen, and back with a reason when the
/// server does not take it.
///
///     private var settings = SettingsActions()
///     ToggleRow(tr("settings.inboxPrefs.stop_all"), isOn: settings.binding(.paused))
@MainActor
struct SettingsActions: DynamicProperty {
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts

    func binding(_ key: SafetyPreference) -> Binding<Bool> {
        Binding { store.preferences?.safety[key] ?? key.defaultValue }
            set: { value in save { try await store.set(key, to: value) } }
    }

    func binding(_ key: InboxPreference) -> Binding<Bool> {
        Binding { store.preferences?.inbox[key] ?? key.defaultValue }
            set: { value in save { try await store.set(key, to: value) } }
    }

    func binding(_ key: NotificationPreference) -> Binding<Bool> {
        Binding { store.preferences?.notifications[key] ?? key.defaultValue }
            set: { value in save { try await store.set(key, to: value) } }
    }

    func save(_ change: @escaping () async throws -> Void) {
        guard isOnline() else { return }
        Task { await run(change) }
    }

    /// True when the server took the change.
    @discardableResult
    func run(_ change: () async throws -> Void, failure: String = "settings.save.error") async -> Bool {
        guard isOnline() else { return false }
        do {
            try await change()
            return true
        } catch {
            if let text = Self.text(for: error, otherwise: failure) { toasts.error(text) }
            return false
        }
    }

    /// Says why nothing happens instead of leaving a dead control.
    func isOnline() -> Bool {
        if NetworkStatus.shared.isOnline { return true }
        toasts.error(tr("settings.save.offline"))
        return false
    }

    /// In our own words. The server's are in English and meant for developers.
    static func text(for error: any Error, otherwise key: String) -> String? {
        guard let error = APIError.shown(error) else { return nil }
        // The server knows how long it takes. Otherwise it is a matter of seconds.
        if error.retryAfter != nil { return SignInProblem(error).message }
        if error.httpStatus == 429 { return tr("settings.save.limited") }
        if error.isOffline, !NetworkStatus.shared.isOnline { return tr("settings.save.offline") }
        return tr(key)
    }
}
