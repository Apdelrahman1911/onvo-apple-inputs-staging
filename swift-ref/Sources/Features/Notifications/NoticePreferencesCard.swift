import SwiftUI

/// The switches people change most, beside the list on a wide screen.
struct NoticePreferencesCard: View {
    let preferences: NoticePreferences
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts

    private static let keys: [NotificationPreference] = [.replies, .likes, .followers, .gameComments, .roomReady]

    var body: some View {
        GroupedSection(tr("alerts.preferences")) {
            ForEach(Self.keys, id: \.self) { key in
                ToggleRow(tr("settings.notif.\(key.rawValue)"), isOn: Binding(get: { preferences.isOn(key) }, set: { set(key, to: $0) }))
            }
            // Nothing can be saved on top of settings that are not known.
            .disabled(!preferences.isLoaded)
            ActionRow(tr("alerts.allSettings"), icon: .settings, accessory: .chevron) { router.open(Route.settings(.notifications)) }
        }
    }

    private func set(_ key: NotificationPreference, to value: Bool) {
        Task {
            do { try await preferences.set(key, to: value) } catch { toasts.failure(error) }
        }
    }
}
