import SwiftUI

/// The link in the mail that confirms an address. It works for whoever opens it.
struct EmailVerificationView: View {
    private enum Phase { case working, done, refused, missing, unreachable }

    let token: String
    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.working
    @State private var attempt = 0

    var body: some View {
        Group {
            switch phase {
            case .working:
                VStack(spacing: OnvoSpacing.lg) {
                    ProgressView().controlSize(.large)
                    Text(tr("auth.verifyEmail.pending")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        .multilineTextAlignment(.center)
                }
                .padding(OnvoSpacing.xl)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            case .done:
                LinkOutcome(art: .icon(.mail), title: tr("auth.verifyEmail.title"), text: tr("auth.verifyEmail.successText")) {
                    OnvoButton(tr("auth.verifyEmail.goToApp"), size: .large, fullWidth: true) { dismiss() }
                }
            case .refused, .missing:
                LinkOutcome(art: .empty(.broken), title: tr("auth.verifyEmail.title"),
                            text: tr(phase == .missing ? "auth.verifyEmail.missingToken" : "auth.verifyEmail.failed")) { again }
            case .unreachable:
                LinkOutcome(art: .empty(.offline), title: tr("auth.verifyEmail.title"),
                            text: tr(NetworkStatus.shared.isOnline ? "auth.error.unreachable" : "auth.error.offline")) {
                    OnvoButton(tr("dm.retry"), size: .large, fullWidth: true) { attempt += 1 }
                }
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .environment(\.authSurface, OnvoColor.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task(id: attempt) { await verify() }
    }

    /// Only a member has an address to send another mail to.
    @ViewBuilder
    private var again: some View {
        if app.isMember, app.status?.user.emailVerified == false {
            OnvoButton(tr("verifyBanner.resend"), size: .large, fullWidth: true) {
                if await VerificationMail.send(app) { dismiss() }
            }
        } else {
            OnvoButton(tr("auth.verifyEmail.goToApp"), size: .large, fullWidth: true) { dismiss() }
        }
    }

    private func verify() async {
        guard (16...128).contains(token.count) else {
            phase = .missing
            return
        }
        phase = .working
        do {
            try await app.api.auth.verifyEmail(token: token)
            phase = .done
            Haptics.play(.success)
            guard app.isMember else { return }
            await app.refreshStatus()
            await settings.load()
        } catch {
            guard let error = APIError.shown(error) else { return }
            phase = [401, 404, 422].contains(error.httpStatus) ? .refused : .unreachable
        }
    }
}

/// Sends the mail with the link, from the reminder and from a link that did not work.
@MainActor
enum VerificationMail {
    static func send(_ app: AppModel) async -> Bool {
        do {
            try await app.api.auth.resendVerificationEmail()
            app.toasts.success(tr("verifyBanner.sent"))
            return true
        } catch {
            guard let error = APIError.shown(error) else { return false }
            app.toasts.error(problem(error))
            return false
        }
    }

    /// Why no link was sent.
    static func problem(_ error: APIError) -> String {
        let problem = SignInProblem(mail: error)
        return problem == .codeNotSent ? tr("verifyBanner.error") : problem.message
    }
}

#if DEBUG
#Preview { EmailVerificationView(token: "").previewsApp() }
#endif
