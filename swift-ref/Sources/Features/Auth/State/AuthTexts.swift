import Foundation

extension SignInProblem {
    @MainActor var message: String {
        switch self {
        case .empty: tr("auth.step.password.title")
        case .identifierMissing: tr("auth.forgot.required")
        case .unknownAccount(let identifier): tr("auth.step.email.unknown", ["identifier": identifier])
        case .login(let failure): failure.message
        case .usernameInvalid: tr("auth.signup.errorUsername")
        case .usernameTaken: tr("settings.account.usernameTaken")
        case .nameInvalid, .refused: tr("auth.signup.errorGeneric")
        case .emailInvalid: tr("settings.account.emailInvalid")
        case .emailTaken: tr("auth.step.email.taken")
        case .passwordShort: tr("auth.signup.errorPassword")
        case .passwordsDiffer: tr("auth.reset.errorMatch")
        case .codeWrong: tr("auth.verifyCode.invalid")
        case .codeIncomplete: tr("auth.reset.codeIncomplete")
        case .codeNotSent: tr("auth.forgot.sendError")
        case .mailDown: tr("auth.error.mail")
        case .wait(let minutes): tr("auth.error.wait", count: minutes)
        case .limited: tr("toast.rateLimited")
        case .offline: tr("auth.error.offline")
        case .unreachable: tr("auth.error.unreachable")
        }
    }
}

extension LoginFailure {
    @MainActor var message: String {
        switch self {
        case .wrongPassword: return tr("auth.login.errorPassword")
        case .useProvider(let providers, let canReset):
            // Only an email on file and no password yet: the reset code makes one.
            guard !providers.isEmpty else { return tr(canReset ? "auth.login.errorPassword" : "auth.login.errorNoCredentials") }
            let names = providers.map(\.name).formatted(.list(type: .or).locale(Locale(identifier: L.shared.locale.rawValue)))
            return tr(canReset ? "auth.login.errorOauth" : "auth.login.errorOauthNoEmail", ["providers": names])
        case .noCredentials: return tr("auth.login.errorNoCredentials")
        case .suspended: return tr("profile.unavailable.suspended")
        case .limited: return tr("auth.login.errorRateLimited")
        case .offline: return tr("auth.error.offline")
        case .other: return tr("auth.error.unreachable")
        }
    }
}

extension ProviderFailure {
    @MainActor func message(_ provider: SignInProvider) -> String {
        switch self {
        case .unavailable: tr("auth.oauth.unavailable", ["provider": provider.name])
        case .notStarted: tr("auth.oauth.startError", ["provider": provider.name])
        case .refused: tr("auth.callback.failed")
        case .apple: tr("auth.oauth.appleFailed")
        case .suspended: tr("profile.unavailable.suspended")
        case .limited: tr("toast.rateLimited")
        case .offline: tr("auth.error.offline")
        }
    }
}

extension SignInReason {
    /// What the sheet says an account is good for.
    @MainActor var title: String {
        switch self {
        case .post, .react: tr("auth.reason.post")
        case .follow: tr("auth.reason.follow")
        case .save, .library: tr("auth.reason.library")
        case .rate: tr("auth.reason.rate")
        case .bookmarks: tr("auth.reason.bookmarks")
        case .notifications: tr("auth.reason.notifications")
        case .messages: tr("auth.reason.messages")
        case .profile: tr("auth.reason.profile")
        case .build: tr("auth.reason.build")
        case .host: tr("auth.reason.host")
        case .join: tr("auth.reason.play")
        case .settings: tr("auth.reason.settings")
        case .general, .approve, .plans: tr("auth.reason.any")
        }
    }
}
