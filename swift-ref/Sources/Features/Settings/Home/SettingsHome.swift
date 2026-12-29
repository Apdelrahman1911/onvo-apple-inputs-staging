import SwiftUI

struct SettingsHome: View {
    @State private var isLeaving = false
    @State private var isSigningOut = false
    @Environment(SettingsStore.self) private var store
    @Environment(MembershipStore.self) private var membership
    @Environment(AppModel.self) private var app
    private var exit = AccountExit()

    var body: some View {
        SettingsPage(tr("settings.title")) {
            // Who is signed in is known without the settings, so only the first visit waits.
            if store.shown == nil, store.info.error == nil, app.status == nil {
                SettingsSkeleton(groups: [2, 5, 3])
            } else {
                SettingsHero(user: app.status?.user, saved: store.shown?.user)
                account
                preferences
                AboutSection()
                leave
            }
        }
        .refreshes { await store.load() }
        .task { await store.loadIfStale() }
        .task { if store.agents.list.value == nil { await store.agents.load() } }
        .alert(tr("settings.signOut.title"), isPresented: $isLeaving) {
            Button(tr("shell.signOut"), role: .destructive) { signOut() }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            let text = tr(app.needsLogin ? "membership.guest.signOut" : "settings.signOut.text")
            Text(exit.isInRoom ? text + " " + tr("settings.signOut.roomText") : text)
        }
    }

    private var account: some View {
        GroupedSection(tr("settings.account.title")) {
            NavigationLink(value: Route.settings(.account)) {
                OnvoRow(tr("settings.home.signIn"), detail: tr("settings.home.signInText"), icon: .key, accessory: .chevron) {
                    if needsVerification { UnverifiedDot() }
                }
            }
            SettingsLink(tr("settings.home.sessions"), icon: .computer, to: .sessions)
            SettingsLink(tr("settings.home.safety"), icon: .shield, to: .safety)
            SettingsLink(tr("settings.home.agents"), detail: agentsDetail, icon: .bot, to: .agents)
            SettingsLink(tr("membership.title"), detail: tr("settings.home.membershipText"), icon: .crown, value: plan, to: .membership)
            SettingsLink(tr("crew.title"), detail: tr("crew.settings"), icon: .people, to: .crew)
        }
        .buttonStyle(.row)
    }

    private var preferences: some View {
        GroupedSection(tr("settings.home.preferences")) {
            SettingsLink(tr("settingsNav.inbox"), icon: .inbox, to: .inbox)
            SettingsLink(tr("settingsNav.notifications"), icon: .bell, to: .notifications)
            SettingsLink(tr("settings.home.appearance"), icon: .palette, to: .appearance)
        }
        .buttonStyle(.row)
    }

    private var leave: some View {
        GroupedSection {
            ActionRow(tr("shell.signOut"), icon: .signOut, isDestructive: true, isLoading: isSigningOut) { isLeaving = true }
        }
    }

    private var needsVerification: Bool {
        guard let user = store.shown?.user else { return false }
        return user.email != nil && !user.emailVerified
    }

    private var agentsDetail: String {
        let agents = store.agents
        if agents.connected.count > 0 { return tr("agents.entry.count", count: agents.connected.count) }
        return tr(agents.isWaiting ? "agents.entry.waiting" : "settings.home.agentsText")
    }

    private var plan: String {
        let tier = membership.tier
        return tr(tier == .creator ? "membership.plan.creator" : membership.hasPlus ? "membership.plan.plus" : "membership.plan.free")
    }

    private func signOut() {
        isSigningOut = true
        Task {
            await exit.signOut()
            isSigningOut = false
        }
    }
}

/// A row that opens a section.
struct SettingsLink: View {
    private let row: OnvoRow<EmptyView>
    private let section: AppLink.SettingsSection

    init(_ title: String, detail: String? = nil, icon: OnvoIcon, value: String? = nil, to section: AppLink.SettingsSection) {
        row = OnvoRow(title, detail: detail, icon: icon, value: value, accessory: .chevron)
        self.section = section
    }

    var body: some View { NavigationLink(value: Route.settings(section)) { row } }
}

private struct UnverifiedDot: View {
    var body: some View {
        Circle()
            .fill(OnvoColor.danger)
            .frame(width: 9, height: 9)
            .accessibilityElement()
            .accessibilityLabel(tr("settings.security.notVerified"))
    }
}

#if DEBUG
#Preview("Settings") { NavigationStack { SettingsHome() }.previewsApp() }
#Preview("Settings, Arabic", traits: .sizeThatFitsLayout) {
    NavigationStack { SettingsHome() }.previewsApp().environment(\.layoutDirection, .rightToLeft)
}
#endif
