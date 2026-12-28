import SwiftUI

/// A new password by mail for a member who does not know the old one, or never had one.
///
///     .sheet(isPresented: $isRecovering) { RecoverPasswordSheet(api: api, identifier: email) { isDone = true } }
///
/// It ends every session, this one too, so the app signs in again with the new password. Only
/// when that does not work it asks for it.
struct RecoverPasswordSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    /// The new password counts, and the app is signed in with it.
    private let onRenewed: () -> Void
    @State private var recovery: PasswordRecovery
    @State private var hasSent = false
    @State private var isDone = false

    init(api: OnvoAPI, identifier: String, onRenewed: @escaping () -> Void) {
        self.onRenewed = onRenewed
        let recovery = PasswordRecovery(auth: api.auth)
        recovery.start(with: identifier)
        _recovery = State(initialValue: recovery)
    }

    var body: some View {
        NavigationStack {
            RecoverStep(recovery: recovery) { hasSent = true }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
                    }
                }
                .navigationDestination(isPresented: $hasSent) {
                    RecoverCodeStep(recovery: recovery, startOver: { hasSent = false }, onDone: signInAgain)
                        .disabled(isDone)
                }
        }
        .environment(\.authSurface, OnvoColor.sheet)
        .interactiveDismissDisabled(hasSent)
    }

    private func signInAgain(_ password: String) {
        isDone = true
        Task {
            if let pair = await recovery.signIn(with: password) {
                await app.signIn(with: pair)
                onRenewed()
                dismiss()
            } else {
                app.toasts.success(tr("auth.recover.done"))
                await app.passwordChanged()
            }
        }
    }
}
