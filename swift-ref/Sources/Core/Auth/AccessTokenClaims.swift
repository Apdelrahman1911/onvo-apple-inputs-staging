import Foundation

/// The readable part of an access token. Only the server can judge whether it is genuine;
/// here it just names an account, and says when a new token is due.
struct AccessTokenClaims: Decodable {
    let sub: String
    /// Unix seconds.
    let exp: Double?

    init?(_ token: String) {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var text = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text),
              let claims = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = claims
    }

    enum CodingKeys: String, CodingKey { case sub, exp }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let number = try? values.decode(Int.self, forKey: .sub) {
            sub = String(number)
        } else {
            sub = try values.decode(String.self, forKey: .sub)
        }
        exp = try? values.decode(Double.self, forKey: .exp)
    }
}

extension TokenStore {
    /// The account that is signed in on this device, also before anything is loaded.
    var account: String? { string(.access).flatMap(AccessTokenClaims.init)?.sub }
}
