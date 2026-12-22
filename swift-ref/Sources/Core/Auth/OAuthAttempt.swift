import Foundation

struct OAuthAttempt {
    let provider: String
    private let nonce = UUID().uuidString

    var returnURL: String {
        "onvo://oauth/\(provider)/callback?nonce=\(nonce)"
    }

    func token(from callback: URL) throws -> String {
        guard let url = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              url.scheme == "onvo", url.host == "oauth", url.path == "/\(provider)/callback",
              url.user == nil, url.password == nil, url.port == nil,
              let items = url.queryItems,
              items.filter({ $0.name == "nonce" }).map(\.value) == [nonce] else {
            throw APIError(httpStatus: 0, rawCode: "invalid_callback", message: "Invalid sign-in callback")
        }
        if let error = items.first(where: { $0.name == "error" })?.value {
            throw APIError(httpStatus: 0, rawCode: error, message: "OAuth failed")
        }
        let tokens = items.filter { $0.name == "ott" }
        guard tokens.count == 1, let token = tokens.first?.value, !token.isEmpty else {
            throw APIError(httpStatus: 0, rawCode: "missing_ott", message: "OAuth callback did not return a token")
        }
        return token
    }
}
