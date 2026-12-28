import SwiftUI

/// Asks for a mail with a code. The answer is the same whether the account exists or not.
struct RecoverStep: View {
    @Bindable var recovery: PasswordRecovery
    let onSent: () -> Void
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.forgot.title"), text: tr("auth.forgot.description")) {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                OnvoTextField(tr("auth.forgot.identifierLabel"), text: $recovery.identifier, prompt: tr("auth.forgot.identifierPlaceholder"),
                              hint: tr("auth.recover.noEmail"), error: recovery.problem(.identifier)?.message, isLatin: true)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($isTyping)
                    .onSubmit(send)
                StepLink(title: tr("auth.help.account"), action: SupportMail.findAccount)
            }
        } actions: {
            OnvoButton(tr("auth.recover.send"), size: .large, fullWidth: true, isLoading: recovery.isBusy, action: send)
                .accessibilityLabel(tr(recovery.isBusy ? "auth.forgot.submitPending" : "auth.recover.send"))
        }
        .onAppear { isTyping = true }
    }

    private func send() {
        Task { if await recovery.send() { onSent() } }
    }
}

/// The code from the mail together with the new password. The account can not be changed here.
struct RecoverCodeStep: View {
    @Bindable var recovery: PasswordRecovery
    let startOver: () -> Void
    /// Gets the new password, for signing in with it right away.
    let onDone: (String) -> Void
    @FocusState private var isTyping: Bool
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        StepPage(title: tr("auth.reset.codeTitle"), text: tr("auth.forgot.sentText")) {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                SentTo(account: recovery.sentTo ?? "", change: tr("auth.forgot.differentAccount"), action: startOver)
                    .disabled(recovery.isBusy)
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    OnvoTextField(tr("auth.reset.codeLabel"), text: $recovery.code, prompt: "ABCD 2345",
                                  error: recovery.problem(.code)?.message, isLatin: true)
                        .monospaced()
                        .textContentType(.oneTimeCode)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .focused($isTyping)
                        .onChange(of: recovery.code) { _, code in
                            let clean = RecoveryCode.grouped(code)
                            if clean != code { recovery.code = clean }
                        }
                    if recovery.needsNewCode {
                        OnvoButton(tr("auth.recover.send"), icon: .refresh, kind: .secondary, size: .small) { sendAgain() }
                            .disabled(recovery.isBusy)
                            .transition(.opacity)
                    } else {
                        Hint(tr("auth.step.code.spam"))
                    }
                }
                NewPasswordFields(recovery: recovery, onSubmit: submit)
            }
            .onvoAnimation(value: recovery.needsNewCode)
        } actions: {
            OnvoButton(tr("auth.reset.submit"), size: .large, fullWidth: true, isLoading: recovery.isBusy, action: submit)
                .accessibilityLabel(tr(recovery.isBusy ? "auth.reset.submitPending" : "auth.reset.submit"))
        }
        .sensoryFeedback(trigger: recovery.problem(.code)) { _, problem in problem == nil ? nil : .warning }
        .onAppear { isTyping = true }
    }

    private func submit() {
        let password = recovery.password
        Task {
            guard await recovery.submit() else { return }
            Haptics.play(.success)
            onDone(password)
        }
    }

    private func sendAgain() {
        Task {
            guard await recovery.send() else { return }
            toasts.success(tr("auth.verifyCode.resent"))
            isTyping = true
        }
    }
}

/// The new password twice, for the code and for the link.
struct NewPasswordFields: View {
    @Bindable var recovery: PasswordRecovery
    let onSubmit: () -> Void
    @FocusState private var focus: PasswordRecovery.Field?

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            if let account = recovery.sentTo { AccountForAutoFill(name: account) }
            OnvoTextField(tr("auth.reset.newPasswordLabel"), text: $recovery.password, hint: tr("auth.reset.description"),
                          error: recovery.problem(.password)?.message, isSecure: true, isLatin: true)
                .submitLabel(.next)
                .focused($focus, equals: .password)
                .onSubmit { focus = .confirmation }
            OnvoTextField(tr("auth.reset.confirmLabel"), text: $recovery.confirmation,
                          error: confirmationProblem, isSecure: true, isLatin: true)
                .submitLabel(.go)
                .focused($focus, equals: .confirmation)
                .onSubmit(onSubmit)
        }
        .textContentType(.newPassword)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .privacySensitive()
    }

    private var confirmationProblem: String? {
        guard let problem = recovery.problem(.confirmation) else { return nil }
        return problem == .refused ? tr("auth.reset.errorGeneric") : problem.message
    }
}
