import AuthenticationServices
import UIKit

/// Present the Google or X sign-in page and receive the one-time token callback.
@MainActor
enum OAuthWebSession {
    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }

    /// Presents `url` and resolves with the final `onvo://…` callback URL, or
    /// throws on cancel/failure.
    static func start(url: URL, scheme: String) async throws -> URL {
        let anchor = Anchor()
        return try await withCheckedThrowingContinuation { cont in
            var session: ASWebAuthenticationSession?
            session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                _ = anchor   // retain anchor + session until the callback fires
                session = nil
                if let callback {
                    cont.resume(returning: callback)
                } else {
                    cont.resume(throwing: error ?? URLError(.userCancelledAuthentication))
                }
            }
            session?.presentationContextProvider = anchor
            session?.prefersEphemeralWebBrowserSession = false
            guard session?.start() == true else {
                session = nil
                cont.resume(throwing: URLError(.cannotLoadFromNetwork))
                return
            }
        }
    }
}
