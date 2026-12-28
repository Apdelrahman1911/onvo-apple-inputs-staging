import SwiftUI

/// What ONVO tells this person about, in the list and as a push.
struct NotificationSettingsView: View {
    @State private var access = PushCard.Access.unknown
    @AppStorage(PushCard.key) private var hiddenUntil = 0.0
    @Environment(SettingsStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    private var settings = SettingsActions()

    var body: some View {
        SettingsPage(tr("settingsNav.notifications")) {
            permission
            LoadedSettings { _, _ in
                GroupedSection(tr("alerts.settings.activity")) {
                    toggle(.messages, .chat)
                    toggle(.replies, .reply)
                    toggle(.likes, .heart)
                    toggle(.followers, .personPlus)
                }
                GroupedSection(tr("alerts.settings.games")) {
                    toggle(.gameComments, .games)
                    toggle(.roomReady, .door, detail: tr("alerts.settings.roomReady"))
                }
                GroupedSection(tr("alerts.settings.stories"), footer: tr("settings.alerts.footer")) {
                    toggle(.storyLikes, .heart)
                    toggle(.storyViews, .eye)
                    toggle(.storyComments, .comment)
                }
            }
            ScheduleSection(.quiet, title: tr("hours.quiet"), text: tr("settings.hours.quietText"))
        }
        .refreshes { await store.load() }
        // Also after a visit to the system settings.
        .task(id: scenePhase) { if scenePhase == .active { access = await PushCard.currentAccess() } }
        .onvoAnimation(value: access)
    }

    private func toggle(_ key: NotificationPreference, _ icon: OnvoIcon, detail: String? = nil) -> some View {
        ToggleRow(tr("settings.notif.\(key.rawValue)"), detail: detail, icon: icon, isOn: settings.binding(key))
    }

    @ViewBuilder
    private var permission: some View {
        switch access {
        case .denied:
            Card {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    HStack(alignment: .top, spacing: OnvoSpacing.md) {
                        Icon(.bellOff, size: 24).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tr("settings.alerts.offTitle")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                                .accessibilityAddTraits(.isHeader)
                            Text(tr("settings.alerts.offText")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    OnvoButton(tr("alerts.push.settings"), fullWidth: true) {
                        if let page = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(page) }
                    }
                }
            }
        case .askable where PushCard.isShown(access, hiddenUntil: hiddenUntil):
            Card { PushCard(access: access) { Task { access = await PushCard.currentAccess() } } }
        case .askable, .unknown, .settled:
            EmptyView()
        }
    }
}

#if DEBUG
#Preview("Notifications") { NavigationStack { NotificationSettingsView() }.previewsApp() }
#endif
