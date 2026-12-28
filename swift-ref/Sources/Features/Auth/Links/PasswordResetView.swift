import SwiftUI

/// The link in the mail about a forgotten password. It belongs to one account, whoever is signed in.
struct PasswordResetView: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    let token: String

    var body: some View {
        ResetPages(api: app.api, token: token, app: app, router: router)
            .environment(\.authSurface, OnvoColor.sheet)
    }
}

private struct ResetPages: View {
    let app: AppModel
    let router: AppRouter
    @State private var link: PasswordRecovery
    /// For a link that does not work any more.
    @State private var code: PasswordRecovery
    @State private var path: [SignInStep] = []
    @State private var isLeaving = false
    @Environment(\.dismiss) private var dismiss

    init(api: OnvoAPI, token: String, app: AppModel, router: AppRouter) {
        self.app = app
        self.router = router
        _link = State(initialValue: PasswordRecovery(auth: api.auth, token: token))
        _code = State(initialValue: PasswordRecovery(auth: api.auth))
    }

    var body: some View {
        NavigationStack(path: $path) {
            first
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
                    }
                }
                .navigationDestination(for: SignInStep.self) { step in
                    if step == .recover {
                        RecoverStep(recovery: code) { if path.last == .recover { path.append(.recoverCode) } }
                    } else {
                        RecoverCodeStep(recovery: code, startOver: { path.removeLast() }, onDone: { _ in path = [] })
                    }
                }
        }
        .interactiveDismissDisabled(isLeaving || !link.password.isEmpty || path.contains(.recoverCode))
    }

    @ViewBuilder
    private var first: some View {
        if link.isDone || code.isDone {
            LinkOutcome(art: .icon(.checkCircle), title: tr("auth.reset.successTitle"), text: tr("auth.recover.done")) {
                OnvoButton(tr("auth.login.submit"), size: .large, fullWidth: true, isLoading: isLeaving, action: signIn)
            }
        } else if link.isLinkDead {
            LinkOutcome(art: .empty(.broken), title: tr("auth.reset.invalidTitle"), text: tr("auth.reset.invalidBody")) {
                OnvoButton(tr("auth.reset.requestAgain"), size: .large, fullWidth: true) { path = [.recover] }
            }
        } else {
            StepPage(title: tr("auth.reset.title")) {
                NewPasswordFields(recovery: link, onSubmit: submit)
            } actions: {
                OnvoButton(tr("auth.reset.submit"), size: .large, fullWidth: true, isLoading: link.isBusy, action: submit)
                    .accessibilityLabel(tr(link.isBusy ? "auth.reset.submitPending" : "auth.reset.submit"))
            }
        }
    }

    private func submit() {
        Task { if await link.submit() { Haptics.play(.success) } }
    }

    /// The new password ended all sessions of its account. Asking the server shows whether the one
    /// on this phone was among them; if so, the app signs out by itself and shows the sign-in.
    private func signIn() {
        isLeaving = true
        Task {
            if app.isMember { await app.refreshStatus() }
            isLeaving = false
            if app.phase == .guest { router.present(.signIn(.general)) } else { dismiss() }
        }
    }
}

#if DEBUG
#Preview("New password") { PasswordResetView(token: String(repeating: "a", count: 48)).previewsApp() }
#Preview("Old link") { PasswordResetView(token: "short").previewsApp() }
#endif
