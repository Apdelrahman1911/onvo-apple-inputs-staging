import SwiftUI

/// "Your username or email." One question for members and for new people.
struct IdentifierStep: View {
    @Bindable var flow: SignInFlow
    let act: SignInActions
    @FocusState private var isTyping: Bool
    @State private var needsHelp = false
    @State private var forgotPassword = false

    var body: some View {
        StepPage(title: tr("auth.step.email.title"), text: tr("auth.step.email.text")) {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                OnvoTextField(tr("auth.login.identifierLabel"), text: $flow.identifier, prompt: tr("auth.login.identifierPlaceholder"),
                              error: flow.problem(.identifier)?.message, isLatin: true)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .focused($isTyping)
                    .onSubmit(next)
                StepLink(title: tr("auth.help.title")) { needsHelp = true }.disabled(flow.isBusy)
            }
        } actions: {
            OnvoButton(tr("auth.step.continue"), size: .large, fullWidth: true, isLoading: flow.isBusy, action: next)
        }
        .onAppear { isTyping = true }
        // The page of the password can only open once the sheet has gone.
        .sheet(isPresented: $needsHelp, onDismiss: { if forgotPassword { (forgotPassword = false, flow.forgotPassword()) } }) {
            SignInHelpSheet { forgotPassword = true }
        }
    }

    private func next() {
        act.run {
            await flow.continueWithIdentifier()
            return nil
        }
    }
}
