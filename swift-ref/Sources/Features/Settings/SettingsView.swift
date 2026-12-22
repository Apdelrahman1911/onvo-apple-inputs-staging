import SwiftUI

/// Settings root — navigates to each sub-screen. Presented as its own
/// navigation stack from the profile.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var vm = SettingsModel()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    navRow("settingsNav.profile", "settingsNav.profileDesc", "person.crop.circle") { EditProfileView(vm: vm) }
                    navRow("settingsNav.account", "settingsNav.accountDesc", "key") { AccountView(vm: vm) }
                    navRow("settingsNav.appearance", "settingsNav.appearanceDesc", "paintbrush") { AppearanceSettingsScreen() }
                }
                Section {
                    navRow("settingsNav.safety", "settingsNav.safetyDesc", "lock.shield") { SafetyView(vm: vm) }
                    navRow("settingsNav.inbox", "settingsNav.inboxDesc", "tray") { InboxPrefsView(vm: vm) }
                    navRow("settingsNav.notifications", "settingsNav.notificationsDesc", "bell") { NotifPrefsView(vm: vm) }
                }
                Section {
                    navRow("hours.title", "hours.hint", "moon") { ScheduleView(kind: .quiet) }
                    navRow("hours.archive", "hours.archiveHint", "archivebox") { ScheduleView(kind: .archive) }
                }
                Section {
                    navRow("settingsNav.sessions", "settingsNav.sessionsDesc", "laptopcomputer") { SessionsView() }
                    navRow("settingsNav.premium", "settingsNav.premiumDesc", "sparkles") { PremiumView() }
                }
                Section {
                    Button(role: .destructive) { Task { await model.logout(); dismiss() } } label: {
                        Label(tr("shell.signOut"), systemImage: "rectangle.portrait.and.arrow.right")
                            .font(.body.weight(.semibold))
                            // Force BOTH the icon and text to danger red (the bordered
                            // style's tint alone doesn't reliably colour the label).
                            .foregroundStyle(OnvoColor.destructive)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(OnvoColor.destructive)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(tr("settings.title"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } } }
            .task { await vm.load(model.api) }
        }
    }

    private func navRow<Dest: View>(_ titleKey: String, _ descKey: String, _ symbol: String,
                                    @ViewBuilder destination: @escaping () -> Dest) -> some View {
        NavigationLink {
            destination()
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr(titleKey)).font(.body)
                    Text(tr(descKey)).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: symbol).foregroundStyle(.primary)
            }
        }
    }
}

/// Toggle-list reused by safety / inbox / notification preferences.
struct PrefToggleList: View {
    let title: String
    let rows: [(key: String, binding: Binding<Bool>)]
    let onChange: () -> Void

    var body: some View {
        Form {
            ForEach(rows, id: \.key) { row in
                Toggle(tr(row.key), isOn: row.binding)
                    .tint(OnvoColor.brand)
            }
            .onChange(of: rowsHash) { onChange() }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
    private var rowsHash: [Bool] { rows.map { $0.binding.wrappedValue } }
}

struct SafetyView: View {
    @Environment(AppModel.self) private var model
    @Bindable var vm: SettingsModel
    private let toggles: [(Preferences.Safety.CodingKeys, WritableKeyPath<Preferences.Safety, Bool>)] = [
        (.allowOnlyRegistered, \.allowOnlyRegistered),
        (.profanityFilter, \.profanityFilter),
        (.allowOnlyVerified, \.allowOnlyVerified),
        (.allowOnlyFromCountry, \.allowOnlyFromCountry),
        (.hideStoriesView, \.hideStoriesView),
        (.hideLikes, \.hideLikes),
        (.allowAnonStories, \.allowAnonStories),
    ]
    var body: some View {
        Form {
            Section {
                Toggle(tr("privacy.account"), isOn: Binding(
                    get: { vm.privateAccount },
                    set: { enabled in Task { await vm.setPrivate(enabled, model: model) } }
                )).tint(OnvoColor.brand).disabled(vm.savingPrivacy || !vm.loaded)
                if !vm.loaded && !vm.loading {
                    Button(tr("timeline.retry")) { Task { await vm.load(model.api) } }
                }
            } footer: {
                Text(tr("privacy.hint"))
            }
            Section {
                ForEach(toggles, id: \.0) { item in
                    Toggle(tr("settings.safety.\(item.0.rawValue)"), isOn: Binding(
                        get: { vm.prefs.safety[keyPath: item.1] },
                        set: { enabled in
                            Task { await vm.saveSafety(model.api, key: item.0, path: item.1, enabled: enabled) }
                        }
                    )).tint(OnvoColor.brand).disabled(vm.savingSafety || !vm.loaded)
                }
            }
            Section {
                NavigationLink(tr("settings.safety.blockedWords")) { BlockedWordsView() }
                NavigationLink(tr("settings.safety.blocked")) { BlockedAccountsView() }
            }
        }
        .navigationTitle(tr("settings.safety.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct InboxPrefsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var vm: SettingsModel
    var body: some View {
        PrefToggleList(title: tr("settings.inboxPrefs.title"), rows: [
            ("settings.inboxPrefs.allow_only_following", $vm.prefs.inbox.allowOnlyFollowing),
            ("settings.inboxPrefs.stop_drawing", $vm.prefs.inbox.stopDrawing),
            ("settings.inboxPrefs.stop_music", $vm.prefs.inbox.stopMusic),
            ("settings.inboxPrefs.stop_movie", $vm.prefs.inbox.stopMovie),
            ("settings.inboxPrefs.stop_all", $vm.prefs.inbox.stopAll),
        ]) { Task { await vm.saveInbox(model.api) } }
    }
}

struct NotifPrefsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var vm: SettingsModel
    var body: some View {
        PrefToggleList(title: tr("settings.notif.title"), rows: [
            ("settings.notif.notify_new_question", $vm.prefs.notifications.notifyNewQuestion),
            ("settings.notif.notify_new_follower", $vm.prefs.notifications.notifyNewFollower),
            ("settings.notif.notify_new_reply", $vm.prefs.notifications.notifyNewReply),
            ("settings.notif.notify_new_like", $vm.prefs.notifications.notifyNewLike),
            ("settings.notif.notify_recommendation", $vm.prefs.notifications.notifyRecommendation),
            ("settings.notif.notify_story_like", $vm.prefs.notifications.notifyStoryLike),
            ("settings.notif.notify_story_views", $vm.prefs.notifications.notifyStoryViews),
        ]) { Task { await vm.saveNotifications(model.api) } }
    }
}

/// Appearance + language as a pushed screen (reuses the same controls as the sheet).
struct AppearanceSettingsScreen: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    var body: some View {
        Form {
            Section(tr("appearance.theme")) {
                Picker(tr("appearance.theme"), selection: Binding(get: { settings.theme }, set: { c in
                    settings.setTheme(c)
                    Task {
                        do { try await model.api.settings.setTheme(c.rawValue) }
                        catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
                    }
                })) {
                    Text(tr("appearance.light")).tag(ThemeChoice.light)
                    Text(tr("appearance.dark")).tag(ThemeChoice.dark)
                    Text(tr("appearance.system")).tag(ThemeChoice.system)
                }.pickerStyle(.segmented)
            }
            Section(tr("appearance.language")) {
                Picker(tr("appearance.language"), selection: Binding(get: { settings.locale }, set: { l in
                    settings.setLocale(l)
                    Task {
                        do { try await model.api.settings.setLanguage(l.rawValue) }
                        catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
                    }
                })) {
                    Text(tr("appearance.english")).tag(AppLocale.en)
                    Text(tr("appearance.arabic")).tag(AppLocale.ar)
                }.pickerStyle(.segmented)
            }
        }
        .navigationTitle(tr("settingsNav.appearance"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ScheduleView: View {
    let kind: DailySchedule.Kind
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var windows: [DailySchedule] = []
    @State private var start = Date(timeIntervalSince1970: 22 * 3600)
    @State private var end = Date(timeIntervalSince1970: 7 * 3600)
    @State private var busy = false
    @State private var ready = false

    private func time(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }

    var body: some View {
        Form {
            Section {
                ForEach(windows) { window in
                    HStack {
                        Text(window.start + " – " + window.end).monospacedDigit()
                        Spacer()
                        Button(role: .destructive) { Task { await remove(window) } } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(tr("hours.remove"))
                    }
                }
                if busy { ProgressView() }
                if !busy && !ready { Button(tr("timeline.retry")) { Task { await load() } } }
            } footer: {
                Text(tr(kind == .quiet ? "hours.hint" : "hours.archiveHint"))
            }
            Section {
                DatePicker(tr("hours.start"), selection: $start, displayedComponents: .hourAndMinute)
                DatePicker(tr("hours.end"), selection: $end, displayedComponents: .hourAndMinute)
                Button(tr("hours.schedule")) { Task { await add() } }
                    .disabled(!ready || time(start) == time(end) ||
                              windows.contains { $0.start == time(start) && $0.end == time(end) })
            }
        }
        .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
        .disabled(busy)
        .navigationTitle(tr(kind == .quiet ? "hours.title" : "hours.archive"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            windows = try await model.api.settings.schedules().filter { $0.type == kind.rawValue }
            ready = true
        } catch { ready = false }
    }

    private func add() async {
        guard ready, !busy else { return }
        let a = time(start), b = time(end)
        busy = true
        defer { busy = false }
        do {
            let id = try await model.api.settings.addSchedule(kind: kind, start: a, end: b)
            windows.append(DailySchedule(id: id, type: kind.rawValue, startsAt: a, endsAt: b))
        } catch { toasts.error(tr("toast.networkError")) }
    }

    private func remove(_ window: DailySchedule) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await model.api.settings.removeSchedule(id: window.id)
            windows.removeAll { $0.id == window.id }
        } catch { toasts.error(tr("toast.networkError")) }
    }
}
