import Foundation
import Security

/// The registration that waits for its code, in the keychain of this device. The password is
/// never part of it.
struct KeychainVault: RegistrationVault {
    private var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "me.onvo.app.registration",
         kSecAttrAccount as String: "pending"]
    }

    func load() -> PendingRegistration? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(PendingRegistration.self, from: data)
    }

    func save(_ registration: PendingRegistration?) {
        SecItemDelete(item as CFDictionary)
        guard let registration, let data = try? JSONEncoder().encode(registration) else { return }
        var query = item
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }
}
