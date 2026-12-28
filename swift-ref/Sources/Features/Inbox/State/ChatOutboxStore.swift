import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Drafts and unsent messages on disk, for one account at a time.
///
/// They are in Application Support, because the system may empty the caches at any moment. The
/// file is encrypted until the first unlock and never part of a backup. When somebody signs
/// out, or another account signs in, everything of the last one is deleted. A login that the
/// server ended leaves it here, see `LeftWork`.
actor ChatOutboxStore {
    static let shared = ChatOutboxStore()

    private let root: URL
    private let isSignedIn: @Sendable () -> Bool
    private var owner: (login: Int, account: String?) = (0, nil)
    private var savedRevision = 0

    init(directory: URL? = nil, isSignedIn: @escaping @Sendable () -> Bool = { TokenStore().string(.vuse) != nil || LeftWork().owner != nil }) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        root = base.appendingPathComponent("onvo-chats", isDirectory: true)
        self.isSignedIn = isSignedIn
    }

    /// Reads what the account left behind. `login` grows with every login, so a late call for
    /// an older one changes nothing.
    func open(_ account: String?, login: Int) -> OutboxArchive {
        guard login > owner.login else { return OutboxArchive() }
        owner = (login, account)
        savedRevision = 0
        guard let account else {
            // At launch nobody is loaded yet, although somebody may be signed in.
            if !isSignedIn() { try? FileManager.default.removeItem(at: root) }
            return OutboxArchive()
        }
        let own = file(of: account)
        for other in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where other.lastPathComponent != own.lastPathComponent {
            try? FileManager.default.removeItem(at: other)
        }
        guard let data = try? Data(contentsOf: own) else { return OutboxArchive() }
        return (try? JSONDecoder().decode(OutboxArchive.self, from: data)) ?? OutboxArchive()
    }

    /// Writes only for the login that is open. Of two versions the newer one stays.
    func save(_ archive: OutboxArchive, login: Int, revision: Int) {
        guard login == owner.login, let account = owner.account, revision > savedRevision else { return }
        savedRevision = revision
        let target = file(of: account)
        guard archive != OutboxArchive() else {
            try? FileManager.default.removeItem(at: target)
            return
        }
        guard let data = try? JSONEncoder().encode(archive) else { return }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #if canImport(Darwin)
        try? data.write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var folder = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        #else
        try? data.write(to: target, options: .atomic)
        #endif
    }

    private func file(of account: String) -> URL {
        let name = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        return root.appendingPathComponent(name).appendingPathExtension("json")
    }
}
