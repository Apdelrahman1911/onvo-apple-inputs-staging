import SwiftUI

struct UsernameStep: View {
    @Bindable var flow: SignInFlow
    let act: SignInActions
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.step.username.title"), text: tr("auth.step.username.text")) {
            UsernameField(username: $flow.username, problem: flow.problem(.username))
                .submitLabel(.continue)
                .focused($isTyping)
                .onSubmit(next)
        } actions: {
            OnvoButton(tr("auth.step.continue"), size: .large, fullWidth: true, isLoading: flow.isBusy, action: next)
        }
        .onAppear { isTyping = true }
    }

    private func next() {
        act.run {
            await flow.continueWithUsername()
            return nil
        }
    }
}

/// The field for a username, with its rule while it is typed.
struct UsernameField: View {
    @Binding var username: String
    let problem: SignInProblem?

    var body: some View {
        OnvoTextField(tr("auth.signup.usernameLabel"), text: $username, prompt: tr("auth.signup.usernamePlaceholder"),
                      prefix: "@", error: error, isLatin: true)
            .keyboardType(.asciiCapable)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    /// A character that can never be part of it is worth saying at once. A name that is still
    /// too short is not.
    private var error: String? {
        if let problem { return problem.message }
        let typed = username.trimmingCharacters(in: .whitespaces)
        let isOdd = typed.unicodeScalars.contains { !Self.allowed.contains($0) } || typed.count > 30
        return isOdd ? tr("auth.signup.errorUsername") : nil
    }

    /// The @ is taken off later, because people paste handles.
    private static let allowed = CharacterSet(charactersIn: "@_abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
}

struct NameStep: View {
    @Bindable var flow: SignInFlow
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.step.name.title"), text: tr("auth.step.name.text")) {
            OnvoTextField(tr("auth.signup.displayNameLabel"), text: $flow.name, prompt: tr("auth.signup.displayNamePlaceholder"),
                          error: flow.problem(.name)?.message, limit: AuthRules.nameLimit)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .submitLabel(.continue)
                .focused($isTyping)
                .onSubmit { if flow.canUseName { flow.continueWithName() } }
        } actions: {
            OnvoButton(tr("auth.step.skip"), kind: .secondary, size: .large, fullWidth: true, action: flow.skipName)
            OnvoButton(tr("auth.step.continue"), size: .large, fullWidth: true, action: flow.continueWithName)
                .disabled(!flow.canUseName || AuthRules.name(flow.name) == nil)
        }
        .onAppear { isTyping = true }
    }
}

struct NewPasswordStep: View {
    @Bindable var flow: SignInFlow
    let act: SignInActions
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.step.newPassword.title")) {
            VStack(alignment: .leading, spacing: 0) {
                AccountForAutoFill(name: flow.email)
                OnvoTextField(tr("auth.login.passwordLabel"), text: $flow.newPassword, hint: tr("auth.reset.description"),
                              error: flow.problem(.newPassword)?.message, isSecure: true, isLatin: true)
                    .textContentType(.newPassword)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .privacySensitive()
                    .focused($isTyping)
                    .onSubmit(next)
            }
        } actions: {
            OnvoButton(tr("auth.step.continue"), size: .large, fullWidth: true, isLoading: flow.isBusy, action: next)
                .accessibilityLabel(tr(flow.isBusy ? "auth.signup.submitPending" : "auth.step.continue"))
        }
        .onAppear { isTyping = true }
    }

    private func next() {
        act.run {
            await flow.register()
            return nil
        }
    }
}
