import SwiftUI

struct ChangePasswordView: View {
    /// Where a reset code would go.
    let email: String?

    private enum Field { case current, new, repeated }
    private enum Problem: Equatable { case wrong, length, match, other(String) }

    @State private var current = ""
    @State private var password = ""
    @State private var repeated = ""
    @State private var problem: Problem?
    @State private var isSaving = false
    @State private var isDone = false
    @State private var isRecovering = false
    @FocusState private var focus: Field?
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private var actions = SettingsActions()

    init(email: String?) { self.email = email }

    var body: some View {
        Group {
            if isDone { done } else { form }
        }
        .sheet(isPresented: $isRecovering) { RecoverPasswordSheet(api: app.api, identifier: email ?? "") { isDone = true } }
        .task { if store.agents.list.value == nil { await store.agents.load() } }
    }

    private var form: some View {
        SettingsEditor(tr("settings.account.changePasswordTitle"), action: tr("settings.password.submit"),
                    canSave: !current.isEmpty && !password.isEmpty && !repeated.isEmpty, isSaving: isSaving, isTall: true, save: save) {
            Text(tr("settings.account.changePasswordDesc")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            // The password manager files the new password under this name.
            AccountForAutoFill(name: app.status?.user.username ?? email ?? "")
            OnvoTextField(tr("settings.password.current"), text: $current, error: problem == .wrong ? tr("settings.password.errorWrong") : nil,
                          isSecure: true, isLatin: true)
                .textContentType(.password)
                .submitLabel(.next)
                .focused($focus, equals: .current)
                .onSubmit { focus = .new }
            OnvoTextField(tr("settings.password.new"), text: $password, hint: tr("settings.password.newPlaceholder"),
                          error: problem == .length ? tr("settings.password.errorLength") : nil, isSecure: true, isLatin: true)
                .textContentType(.newPassword)
                .submitLabel(.next)
                .focused($focus, equals: .new)
                .onSubmit { focus = .repeated }
            OnvoTextField(tr("settings.password.confirm"), text: $repeated, error: lastProblem, isSecure: true, isLatin: true)
                .textContentType(.newPassword)
                .submitLabel(.done)
                .focused($focus, equals: .repeated)
                .onSubmit(save)
            help
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onChange(of: [current, password, repeated]) { problem = nil }
    }

    private var lastProblem: String? {
        switch problem {
        case .match: tr("settings.password.errorMatch")
        case .other(let text): text
        default: nil
        }
    }

    @ViewBuilder
    private var help: some View {
        if email == nil {
            InfoNote(tr("settings.security.passwordNoEmail"), icon: .mail)
        } else {
            InfoNote(tr("settings.security.passwordHelp"), icon: .help, actionTitle: tr("settings.security.passwordReset")) { isRecovering = true }
        }
    }

    /// Agents have keys of their own, which a new password does not end.
    private var done: some View {
        let hasAgents = !store.agents.connected.isEmpty
        return SettingsEditor(tr("settings.account.changePasswordTitle"), action: tr("agents.done"), canSave: true, isSaving: false, isTall: true,
                           save: { dismiss() }) {
            EmptyState(icon: .checkCircle, title: tr("settings.password.success"), message: hasAgents ? tr("settings.security.agentsStay") : nil) {
                if hasAgents {
                    OnvoButton(tr("agents.entry.manage"), icon: .bot, kind: .secondary) {
                        router.afterClosing(dismiss) { $0.open(Route.settings(.agents)) }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func save() {
        guard !isSaving, !current.isEmpty else { return }
        guard AuthRules.isNewPassword(password) else { return problem = .length }
        guard password == repeated else { return problem = .match }
        guard actions.isOnline() else { return }
        isSaving = true
        focus = nil
        Task {
            defer { isSaving = false }
            guard await OwnerCheck.confirm() else { return }
            do {
                try await app.api.auth.changePassword(current: current, new: password)
                (current, password, repeated) = ("", "", "")
                Haptics.play(.success)
                UIAccessibility.post(notification: .announcement, argument: tr("settings.password.success"))
                withOnvoAnimation { isDone = true }
            } catch {
                // This 401 is about the password. The session goes on.
                if (error as? APIError)?.httpStatus == 401 {
                    problem = .wrong
                    focus = .current
                } else {
                    problem = SettingsActions.text(for: error, otherwise: "settings.password.error").map(Problem.other)
                }
            }
        }
    }
}

#if DEBUG
#Preview("Change password") { Color.clear.sheet(isPresented: .constant(true)) { ChangePasswordView(email: "maya@example.com") }.previewsApp() }
#endif
