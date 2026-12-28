import Foundation

/// Another ONVO app asks to use this account: `/authorize?client_id&redirect_uri&state`.
///
/// Only addresses that we know are accepted. Refusing opens the address too, before the server
/// has seen it, so an unknown one could send people anywhere.
struct AuthorizeRequest: Equatable, Sendable {
    let clientID: String
    let redirectURI: String
    let state: String?
    let appName: String

    private static let apps: [String: (name: String, addresses: [String])] = [
        "tv": ("ONVO TV", ["https://tv.onvo.me", "onvotv://auth"]),
    ]

    init?(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            let values = items.filter { $0.name == name }.compactMap(\.value)
            // Two values for one name: the server and the app might read different ones.
            return values.count == 1 ? values[0] : nil
        }
        guard let client = value("client_id"), let app = Self.apps[client],
              let address = value("redirect_uri"),
              app.addresses.contains(where: { Self.bare($0) == Self.bare(address) }) else { return nil }
        clientID = client
        redirectURI = address
        state = value("state")
        appName = app.name
    }

    func approval(code: String) -> URL? { answer("code", code) }
    var refusal: URL? { answer("error", "access_denied") }

    private func answer(_ name: String, _ value: String) -> URL? {
        var parts = URLComponents(string: redirectURI)
        // Everything that has a meaning in a query is escaped, because the state must come back unchanged.
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let answers = [(name, value)] + (state.map { [("state", $0)] } ?? [])
        parts?.percentEncodedQuery = answers.map { name, value in
            name + "=" + (value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }.joined(separator: "&")
        return parts?.url
    }

    private static func bare(_ address: String) -> String {
        var address = address
        while address.hasSuffix("/") { address.removeLast() }
        return address
    }
}
