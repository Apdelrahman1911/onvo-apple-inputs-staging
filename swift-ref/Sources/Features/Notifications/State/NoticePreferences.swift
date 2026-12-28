import Foundation

/// The notification switches as this screen needs them: which kinds to hide, and changing one.
/// It keeps nothing of its own. A copy here would bring old switches back over newer ones from
/// the settings screen or another device.
@MainActor
struct NoticePreferences {
    let settings: SettingsStore

    private var switches: PreferenceSwitches<NotificationPreference>? { settings.preferences?.notifications }

    var isLoaded: Bool { switches != nil }

    func isOn(_ key: NotificationPreference) -> Bool { switches?[key] ?? key.defaultValue }

    /// The server looks at a switch only when it writes a row, so older rows are hidden here.
    func shows(_ notice: AppNotification) -> Bool { notice.preference.map(isOn) ?? true }

    func load() async { await settings.loadIfStale() }

    func set(_ key: NotificationPreference, to value: Bool) async throws { try await settings.set(key, to: value) }
}
