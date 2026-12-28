import Foundation
import Security

/// Keychain-backed secret storage. The web keeps the access token in a
/// JS-readable cookie and the refresh token in an httpOnly cookie; iOS instead
/// keeps all three secrets (access, refresh, anonymous `vuse`/guest token) in
/// the Keychain with `AfterFirstUnlockThisDeviceOnly` so background refresh
/// works while the secret never leaves the device or lands in an iCloud backup.
/// iOS keeps these items when the app is deleted, so a new installation finds them again.
struct TokenStore: Sendable {
    enum Key: String, CaseIterable {
        case access = "onvo.access_token"
        case refresh = "onvo.refresh_token"
        case vuse = "onvo.vuse"            // user-session anonymous alias
        case anon = "onvo.anon_token"      // pre-login guest session token
        case anonVuse = "onvo.anon_vuse"
        case accessExpiry = "onvo.access_expiry" // unix seconds, for proactive refresh
        case playGuest = "onvo.play_guest" // who a guest is in the rooms, see `GuestPass`
    }

    private let service = "me.onvo.app.tokens"

    func string(_ key: Key) -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func set(_ value: String?, for key: Key) {
        guard let value, let data = value.data(using: .utf8) else {
            remove(key); return
        }
        var query = baseQuery(key)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecSuccess {
            SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        } else {
            query.merge(attributes) { _, new in new }
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    func remove(_ key: Key) {
        SecItemDelete(baseQuery(key) as CFDictionary)
    }

    /// Wipe the signed-in user's secrets (keep who the guest of this device is).
    func clearUser() {
        [Key.access, .refresh, .vuse, .accessExpiry].forEach(remove)
    }

    func clearAll() {
        Key.allCases.forEach(remove)
    }

    private func baseQuery(_ key: Key) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
    }
}
