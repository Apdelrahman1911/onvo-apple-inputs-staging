import Foundation
import Security

/// The language of the app and a few small pictures, for the app and its extensions.
///
/// They lie in a group of the keychain. Unlike a shared folder, every build may use one without registering it at Apple first.
/// The login of the member lies in another group, which the extensions can not read.
enum SharedStore {
    /// The language of the app, which can be another one than that of the phone.
    static var language: AppLocale {
        get { AppLocale.known(data("language", of: .values).map { String(decoding: $0, as: UTF8.self) }) ?? .ofDevice }
        set { set(Data(newValue.rawValue.utf8), for: "language", of: .values) }
    }

    enum Kind: String { case values = "me.onvo.shared", pictures = "me.onvo.shared.pictures" }

    static func data(_ name: String, of kind: Kind) -> Data? {
        var found: CFTypeRef?
        let query = item(kind, name).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    @discardableResult
    static func set(_ data: Data, for name: String, of kind: Kind) -> Bool {
        // The lock screen shows it, so it has to be readable while the phone is locked.
        let value: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(item(kind, name) as CFDictionary, value as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(item(kind, name).merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    static func removeAll(_ kind: Kind) { SecItemDelete(item(kind, nil) as CFDictionary) }

    private static func item(_ kind: Kind, _ name: String?) -> [CFString: Any] {
        var item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: kind.rawValue]
        if let name { item[kSecAttrAccount] = name }
        // With the prefix of the team, which only the build knows.
        if let group = Bundle.main.object(forInfoDictionaryKey: "OnvoSharedGroup") as? String { item[kSecAttrAccessGroup] = group }
        return item
    }
}

extension Bundle {
    /// The app itself, also from inside one of its extensions, which lie in its folder.
    static let onvo: Bundle = {
        guard Bundle.main.bundleURL.pathExtension == "appex" else { return .main }
        return Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()) ?? .main
    }()
}
