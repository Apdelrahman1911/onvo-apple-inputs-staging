import SwiftUI

/// Where this account is signed in.
struct DevicesView: View {
    @State private var devices: DeviceList?
    @State private var shown: DeviceRow?
    @State private var leaving: DeviceRow?
    /// Chosen in the sheet. The question belongs to the page and waits until the sheet has gone.
    @State private var chosen: DeviceRow?
    @State private var asksToLeaveHere = false
    @State private var asksToLeaveAll = false
    @State private var isLeaving = false
    @State private var changesPassword = false
    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    private var exit = AccountExit()
    private var actions = SettingsActions()

    var body: some View {
        SettingsPage(tr("settings.home.sessions")) {
            Text(tr("settings.sessions.description")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            if let devices, devices.state.value != nil {
                list(devices)
            } else if let devices, devices.state.error != nil {
                SettingsFailure(tr("settings.devices.error")) { await devices.load { await app.registerDevice() } }
            } else {
                SettingsSkeleton(groups: [1, 3])
            }
        }
        .refreshes { await load() }
        .task { await load() }
        .sheet(item: $shown, onDismiss: askAboutChosen) { device in DeviceDetails(device: device) { chosen = device } }
        .sheet(isPresented: $changesPassword) { ChangePasswordView(email: store.shown?.user.email) }
        .alert(leaving.map(DeviceWords.name) ?? "", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, presenting: leaving) { device in
            Button(tr("settings.sessions.logOut"), role: .destructive) { signOut(device) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { _ in Text(tr("settings.sessions.logOutBody")) }
        .alert(tr("settings.sessions.thisDevice"), isPresented: $asksToLeaveHere) {
            Button(tr("settings.sessions.logOut"), role: .destructive) { leave(everywhere: false) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.sessions.logOutCurrentBody")) }
        .alert(tr("settings.devices.signOutAll"), isPresented: $asksToLeaveAll) {
            Button(tr("settings.devices.signOutAll"), role: .destructive) { leave(everywhere: true) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.devices.signOutAllText")) }
    }

    private func load() async {
        let devices = devices ?? DeviceList(api: app.api)
        self.devices = devices
        await devices.load { await app.registerDevice() }
        // Another device may have changed the address that a reset code would go to.
        await store.loadIfStale()
    }

    @ViewBuilder
    private func list(_ devices: DeviceList) -> some View {
        if let current = devices.current {
            GroupedSection(tr("settings.sessions.thisDevice")) { row(current) }
        }
        GroupedSection(tr("settings.devices.other")) {
            if devices.others.isEmpty {
                Text(tr("settings.devices.onlyThis"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.vertical, OnvoSpacing.md)
            }
            ForEach(devices.others) { row($0) }
        }
        .onvoAnimation(value: devices.others.map(\.id))
        GroupedSection {
            ActionRow(tr("settings.devices.signOutAll"), icon: .signOut, isDestructive: true, isLoading: isLeaving) { asksToLeaveAll = true }
        }
        InfoNote(tr("settings.devices.help"), icon: .shield, actionTitle: tr("settings.account.changePassword")) { changesPassword = true }
    }

    private func row(_ device: DeviceRow) -> some View {
        HStack(spacing: 0) {
            Button { shown = device } label: {
                OnvoRow(DeviceWords.name(device), detail: DeviceWords.detail(device), icon: DeviceWords.icon(device))
            }
            .buttonStyle(.row)
            IconButton(.signOut, label: tr("settings.sessions.logOut") + ", " + DeviceWords.name(device)) { ask(device) }
                .padding(.trailing, OnvoSpacing.sm)
        }
        .transition(.opacity)
    }

    private func ask(_ device: DeviceRow) { if device.isCurrent { asksToLeaveHere = true } else { leaving = device } }

    private func askAboutChosen() {
        guard let device = chosen else { return }
        chosen = nil
        ask(device)
    }

    private func signOut(_ device: DeviceRow) {
        guard let devices else { return }
        Task {
            if await actions.run({ try await devices.signOut(device) }, failure: "settings.devices.signOutError") {
                toasts.success(tr("settings.devices.signedOut", ["device": DeviceWords.name(device)]))
            }
        }
    }

    private func leave(everywhere: Bool) {
        isLeaving = true
        Task {
            await exit.signOut(everywhere: everywhere)
            isLeaving = false
        }
    }
}

/// A session in words.
@MainActor
enum DeviceWords {
    static func name(_ device: DeviceRow) -> String {
        let label = device.label
        if let name = label.name { return OnvoFormat.leftToRight(name) }
        switch (device.platform, label.kind) {
        case ("android", _): return tr("settings.devices.android")
        case ("web", _), (_, .computer): return tr("settings.devices.web")
        default: return tr("settings.devices.unknown")
        }
    }

    static func icon(_ device: DeviceRow) -> OnvoIcon {
        switch device.label.kind {
        case .phone, .tablet: .phoneDevice
        case .computer: .computer
        case .other: .globe
        }
    }

    static func detail(_ device: DeviceRow) -> String? {
        if device.isCurrent {
            let version = [device.osVersion.map { "iOS " + $0 }, device.appVersion.map { "ONVO " + $0 }].compactMap { $0 }
            return version.isEmpty ? nil : OnvoFormat.leftToRight(version.joined(separator: " · "))
        }
        let parts = [device.ipAddress.map(OnvoFormat.leftToRight), seen(device).map { tr("settings.sessions.lastSeen", ["when": $0]) }]
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }

    static func seen(_ device: DeviceRow) -> String? {
        device.lastSeenAt.flatMap(RelativeTime.date(from:)).map { OnvoFormat.spoken($0) }
    }
}

/// Everything the server knows about one session.
private struct DeviceDetails: View {
    let device: DeviceRow
    let signOut: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(DeviceWords.name(device), subtitle: device.isCurrent ? tr("settings.sessions.thisDevice") : nil)
            ScrollView {
                GroupedSection(isRaised: true) {
                    fact("settings.devices.seen", device.isCurrent ? tr("agents.row.justNow") : DeviceWords.seen(device))
                    fact("settings.devices.address", device.ipAddress.map(OnvoFormat.leftToRight))
                    fact("settings.devices.system", device.osVersion.map { OnvoFormat.leftToRight((device.platform == "ios" ? "iOS " : "") + $0) })
                    fact("settings.devices.app", device.appVersion.map(OnvoFormat.leftToRight))
                    fact("settings.devices.since", device.createdAt.flatMap(RelativeTime.date(from:)).map {
                        OnvoFormat.dateTime($0)
                    })
                }
                .padding(OnvoSpacing.page)
                .readableWidth()
            }
            .bottomActionBar {
                OnvoButton(tr("settings.sessions.logOut"), icon: .signOut, kind: .destructive, size: .large, fullWidth: true) {
                    signOut()
                    dismiss()
                }
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func fact(_ key: String, _ value: String?) -> some View {
        if let value { OnvoRow(tr(key), value: value).accessibilityElement(children: .combine) }
    }
}

#if DEBUG
#Preview("Devices") { NavigationStack { DevicesView() }.previewsApp() }
#endif
