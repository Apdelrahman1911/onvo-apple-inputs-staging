import SwiftUI

struct PasswordStep: View {
    @Bindable var flow: SignInFlow
    let act: SignInActions
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.step.password.title"), text: tr("auth.step.password.for", ["identifier": flow.email])) {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                if flow.hasRecovered { InfoNote(tr("auth.recover.done"), icon: .checkCircle, tone: .highlight) }
                AccountForAutoFill(name: flow.email)
                OnvoTextField(tr("auth.login.passwordLabel"), text: $flow.password, prompt: tr("auth.login.passwordPlaceholder"),
                              error: flow.problem(.password)?.message, isSecure: true, isLatin: true)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .privacySensitive()
                    .focused($isTyping)
                    .onSubmit(submit)
                VStack(alignment: .leading, spacing: 0) {
                    StepLink(title: tr("auth.login.forgot"), action: flow.forgotPassword)
                    if flow.canCreateAccount {
                        StepLink(title: tr("auth.step.email.create", ["email": flow.email]), action: flow.createAccount)
                    }
                }
                .disabled(flow.isBusy)
                if !providers.isEmpty { otherWays }
            }
            .onvoAnimation(value: providers)
        } actions: {
            OnvoButton(tr("auth.login.submit"), size: .large, fullWidth: true, isLoading: flow.isBusy, action: submit)
                .accessibilityLabel(tr(flow.isBusy ? "auth.login.submitPending" : "auth.login.submit"))
        }
        .sensoryFeedback(trigger: flow.problem(.password)) { _, problem in problem == nil ? nil : .error }
        .onAppear { isTyping = true }
        .onChange(of: providers) { _, providers in
            // The way in is a button now, and the keyboard would hide it.
            if !providers.isEmpty { isTyping = false }
        }
    }

    /// The account has no password, but these.
    private var providers: [SignInProvider] {
        if case .login(.useProvider(let providers, _)) = flow.problem(.password) { return providers }
        return []
    }

    private var otherWays: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Text(tr("auth.step.password.other"))
                .onvoFont(.headline)
                .foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
            ForEach(providers, id: \.self) { provider in
                ProviderButton(provider: provider, isRunning: act.running == provider) { act.start(provider) }
            }
            .disabled(act.running != nil || flow.isBusy)
        }
        .transition(.opacity)
    }

    private func submit() {
        act.run { await flow.signIn() }
    }
}

/// Password AutoFill fills and saves a password for the name it finds next to it. The name was
/// typed one page earlier, so it is repeated here where nobody sees it.
struct AccountForAutoFill: View {
    let name: String

    var body: some View {
        TextField("", text: .constant(name))
            .textContentType(.username)
            .frame(width: 1, height: 1)
            .opacity(0.011)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
