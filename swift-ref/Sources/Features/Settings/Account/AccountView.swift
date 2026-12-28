import SwiftUI

/// Sign-in and security.
struct AccountView: View {
    private enum Sheet: String, Identifiable {
        case username, email, phone, personal, password
        var id: Self { self }
    }

    private enum Resend { case idle, sending, sent }

    @State private var sheet: Sheet?
    @State private var showsClosing = false
    @State private var asksToDeactivate = false
    @State private var isDeactivating = false
    @State private var resend = Resend.idle
    @Environment(SettingsStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppModel.self) private var app
    private var actions = SettingsActions()
    private var exit = AccountExit()

    var body: some View {
        SettingsPage(tr("settings.home.signIn")) {
            LoadedSettings { info, _ in
                signIn(info.user)
                personal
                security(info.user)
                if let linked = info.user.oauth { providers(linked) }
                closing
            }
        }
        .refreshes { await store.load() }
        .sheet(item: $sheet) { editor($0) }
        .navigationDestination(isPresented: $showsClosing) { CloseAccountView() }
        .alert(tr("settings.account.deactivate"), isPresented: $asksToDeactivate) {
            Button(tr("settings.account.deactivate"), role: .destructive, action: deactivate)
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("settings.account.deactivateConfirmBody")) }
    }

    @ViewBuilder
    private func editor(_ sheet: Sheet) -> some View {
        if let user = store.shown?.user {
            switch sheet {
            case .username: UsernameEditor(current: user.username ?? "", api: app.api)
            case .email: EmailEditor(current: user.email ?? "")
            case .phone: PhoneEditor(current: user.phone ?? "")
            case .personal: ProfileSetupView(accountID: user.id, isPrompt: false)
            case .password: ChangePasswordView(email: user.email)
            }
        }
    }

    // MARK: Groups

    private func signIn(_ user: SettingsInfo.User) -> some View {
        GroupedSection(tr("settings.security.signIn")) {
            row("settings.account.username", .mention, user.username.map { OnvoFormat.leftToRight("@" + $0) }) { sheet = .username }
            row("settings.account.email", .mail, user.email, detail: user.email.map { _ in
                tr(user.emailVerified ? "settings.security.verified" : "settings.security.notVerified")
            }) { sheet = .email }
            if user.email != nil, !user.emailVerified {
                ActionRow(tr(resend == .sent ? "verifyBanner.sentShort" : "verifyBanner.resend"), icon: resend == .sent ? .check : .send,
                          isLoading: resend == .sending, action: sendVerification)
                    .disabled(resend == .sent)
            }
            row("settings.account.phone", .phone, user.phone.map(OnvoFormat.leftToRight)) { sheet = .phone }
        }
        .onChange(of: user.email) { resend = .idle }
    }

    private var personal: some View {
        GroupedSection(tr("settings.security.personal")) {
            ActionRow(tr("setup.details"), icon: .person, accessory: .chevron) { sheet = .personal }
        }
    }

    private func security(_ user: SettingsInfo.User) -> some View {
        GroupedSection(tr("settings.security.title")) {
            ActionRow(tr("settings.account.changePassword"), icon: .lock, accessory: .chevron) { sheet = .password }
            SettingsLink(tr("settings.home.sessions"), icon: .computer, to: .sessions).buttonStyle(.row)
        }
    }

    private func providers(_ linked: SettingsInfo.Providers) -> some View {
        GroupedSection(tr("settings.security.linked"), footer: tr("settings.security.linkedNote")) {
            provider(.google, linked.google)
            provider(.apple, linked.apple)
            provider(.twitter, linked.twitter)
        }
    }

    private var closing: some View {
        GroupedSection(tr("settings.account.dangerZone")) {
            ActionRow(tr("settings.account.deactivate"), detail: tr("settings.account.deactivateDesc"), icon: .eyeOff,
                      isLoading: isDeactivating) { asksToDeactivate = true }
            ActionRow(tr("settings.account.delete"), icon: .trash, isDestructive: true, accessory: .chevron) { showsClosing = true }
        }
    }

    // MARK: Rows

    private func row(_ key: String, _ icon: OnvoIcon, _ value: String?, detail: String? = nil, action: @escaping () -> Void) -> some View {
        ActionRow(tr(key), detail: detail, icon: icon, value: value.map(OnvoFormat.leftToRight) ?? tr("settings.account.notSet"),
                  accessory: .chevron, action: action)
    }

    private func provider(_ provider: SignInProvider, _ isLinked: Bool) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            ProviderMark(provider: provider)
            Text(verbatim: provider.name).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(tr(isLinked ? "settings.account.connectedYes" : "settings.account.connectedNo"))
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.textSecondary)
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    // MARK: Saving

    private func sendVerification() {
        guard actions.isOnline() else { return }
        resend = .sending
        Task {
            resend = await VerificationMail.send(app) ? .sent : .idle
        }
    }

    private func deactivate() {
        isDeactivating = true
        Task {
            _ = await exit.close(.deactivate)
            isDeactivating = false
        }
    }
}

/// The sign of a company, in its own colors.
struct ProviderMark: View {
    let provider: SignInProvider

    var body: some View {
        Group {
            switch provider {
            // Apple's own symbol is the only one its rules allow.
            case .apple: Image(systemName: "apple.logo").resizable().scaledToFit().padding(1)
            case .google: Image("GoogleLogo").renderingMode(.original).resizable().scaledToFit()
            case .twitter: Image("XLogo").renderingMode(.template).resizable().scaledToFit().padding(1)
            }
        }
        .foregroundStyle(OnvoColor.text)
        .frame(width: 22, height: 22)
        .frame(minWidth: 26)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Sign-in and security") { NavigationStack { AccountView() }.previewsApp() }
#endif
