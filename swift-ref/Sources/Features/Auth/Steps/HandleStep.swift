import SwiftUI

/// Once after the first sign-in with Google, Apple or X: the name the server chose, or a better one.
struct HandleStep: View {
    @Bindable var newcomer: Newcomer
    let act: SignInActions
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(title: tr("auth.step.username.title"), text: tr("auth.step.username.text")) {
            UsernameField(username: $newcomer.username, problem: newcomer.problem)
                .submitLabel(.continue)
                .focused($isTyping)
                .onSubmit(save)
        } actions: {
            // A handle can be long, so each button has the whole width.
            VStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("auth.step.continue"), size: .large, fullWidth: true, isLoading: newcomer.isBusy, action: save)
                OnvoButton(tr("auth.step.username.keep", ["handle": OnvoFormat.leftToRight("@" + newcomer.given)]),
                           kind: .secondary, size: .large, fullWidth: true) { act.run { newcomer.session() } }
                    .disabled(newcomer.isBusy)
            }
        }
        // The account exists. There is nothing to go back to.
        .navigationBarBackButtonHidden()
        .onAppear { isTyping = true }
    }

    private func save() {
        act.run { await newcomer.save() ? newcomer.session() : nil }
    }
}
