import AuthenticationServices
import Foundation
import Observation

/// Signing in with Google, Apple or X. It ends with the tokens and does not install them.
@MainActor @Observable
final class ProviderSignIn {
    /// The provider whose page is open or whose answer is being checked.
    var running: SignInProvider?

    @ObservationIgnored private let auth: AuthAPI
    @ObservationIgnored private let apple = AppleSignIn()

    init(auth: AuthAPI) { self.auth = auth }

    /// Nil when the person stopped it, which is no failure. Throws a `ProviderFailure`.
    func start(_ provider: SignInProvider) async throws -> TokenPair? {
        provider == .apple ? try await withApple() : try await inBrowser(provider)
    }

    private func withApple() async throws -> TokenPair? {
        let credential: ASAuthorizationAppleIDCredential
        do {
            credential = try await apple.signIn()
        } catch {
            if (error as? ASAuthorizationError)?.code == .canceled { return nil }
            throw ProviderFailure.apple
        }
        guard let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else { throw ProviderFailure.apple }
        return try await stage(.exchange, .apple) {
            // Apple tells the name and the address only the first time.
            try await auth.apple(identityToken: token, firstName: credential.fullName?.givenName,
                                 lastName: credential.fullName?.familyName, email: credential.email)
        }
    }

    private func inBrowser(_ provider: SignInProvider) async throws -> TokenPair? {
        let attempt = OAuthAttempt(provider: provider.rawValue)
        guard let page = try await stage(.start, provider, {
            try await auth.oauthURL(provider.rawValue, returnUrl: attempt.returnURL)
        }) else { return nil }

        let callback: URL
        do {
            callback = try await OAuthWebSession.start(url: page, scheme: "onvo")
        } catch {
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin { return nil }
            if (error as? URLError)?.code == .userCancelledAuthentication { return nil }
            throw ProviderFailure.notStarted
        }
        // The callback counts only with the number of this attempt in it.
        guard let ticket = try await stage(.callback, provider, { try attempt.token(from: callback) }) else { return nil }
        return try await stage(.exchange, provider) { try await auth.exchangeOtt(ticket) }
    }

    private func stage<Value>(_ stage: ProviderFailure.Stage, _ provider: SignInProvider,
                              _ work: () async throws -> Value) async throws -> Value? {
        do {
            return try await work()
        } catch {
            guard let shown = APIError.shown(error), let failure = ProviderFailure(shown, provider: provider, stage: stage) else { return nil }
            throw failure
        }
    }
}
