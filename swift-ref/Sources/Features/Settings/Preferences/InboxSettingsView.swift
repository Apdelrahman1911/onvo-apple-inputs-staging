import SwiftUI

/// Who may write, and what.
struct InboxSettingsView: View {
    @Environment(SettingsStore.self) private var store
    private var settings = SettingsActions()

    var body: some View {
        SettingsPage(tr("settingsNav.inbox")) {
            LoadedSettings { _, preferences in
                // The choices below keep their values and count again after the pause.
                let isPaused = preferences.inbox[.paused]
                GroupedSection(tr("settings.inbox.who")) {
                    ToggleRow(tr("settings.inboxPrefs.stop_all"), detail: tr("settings.inbox.pausedText"), icon: .pause,
                              isOn: settings.binding(InboxPreference.paused))
                    ToggleRow(tr("settings.inboxPrefs.allow_only_following"), detail: tr("settings.inbox.followingText"), icon: .personCheck,
                              isOn: settings.binding(InboxPreference.followingOnly))
                        .disabled(isPaused)
                }
                GroupedSection(tr("settings.inbox.dm.title"), footer: tr("settings.inbox.dm.hint")) {
                    Menu {
                        Picker(tr("settings.inbox.dm.from"), selection: Binding { preferences.directAudience } set: { choice in
                            settings.save { try await store.setDirectAudience(choice) }
                        }) {
                            ForEach(DirectAudience.allCases, id: \.self) { Text(tr($0.titleKey)).tag($0) }
                        }
                    } label: {
                        OnvoRow(tr("settings.inbox.dm.from"), detail: tr(preferences.directAudience.titleKey),
                                icon: .people, accessory: .chevron)
                    }
                    .buttonStyle(.row)
                }
                .disabled(isPaused)
                GroupedSection(tr("settings.inbox.questions")) {
                    ToggleRow(tr("settings.inbox.stopAnonymous"), icon: .eyeOff, isOn: settings.binding(InboxPreference.stopAnonymous))
                    ToggleRow(tr("settings.inbox.plusOnly"), icon: .crown, isOn: settings.binding(InboxPreference.plusOnly))
                }
                .disabled(isPaused)
                GroupedSection(tr("settings.inbox.content"), footer: tr("settings.inbox.contentText")) {
                    ToggleRow(tr("settings.inboxPrefs.stop_drawing"), icon: .pencil, isOn: settings.binding(InboxPreference.noDrawings))
                    ToggleRow(tr("settings.inboxPrefs.stop_music"), icon: .music, isOn: settings.binding(InboxPreference.noMusic))
                    ToggleRow(tr("settings.inboxPrefs.stop_movie"), icon: .film, isOn: settings.binding(InboxPreference.noMovies))
                }
                .disabled(isPaused)
            }
            ScheduleSection(.archive, title: tr("hours.archive"), text: tr("settings.hours.archiveText"))
        }
        .refreshes { await store.load() }
    }
}

#if DEBUG
#Preview("Inbox settings") { NavigationStack { InboxSettingsView() }.previewsApp() }
#endif
