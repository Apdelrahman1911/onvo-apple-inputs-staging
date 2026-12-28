import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Raw, signed-in API envelopes for opt-in offline reads. Only a transport
/// failure can use a cached response. Scope each ticket to the original
/// session and let the latest request for that key own the disk update.
actor ResponseCache {
    static let shared = ResponseCache()

    struct Ticket: Sendable {
        fileprivate let scope: String
        fileprivate let key: String
        fileprivate let id = UUID()
    }
    private struct CacheKey: Hashable {
        let scope: String
        let key: String
    }
    private var latest: [CacheKey: UUID] = [:]
    private let fm = FileManager.default
    private let folder: URL
    /// Soft cap on total cache size; oldest files are evicted past this.
    private let maxBytes = 6 * 1024 * 1024
    /// Never serve cache older than this (avoid showing ancient data).
    private let maxAge: TimeInterval = 14 * 24 * 60 * 60
    /// Trim is O(cache size) — amortize it across writes instead of every write.
    private var writesSinceTrim = 0
    private let trimEvery = 25

    /// The account that is signed in now. Asked for every file.
    private let owner: @Sendable () -> String?

    init(directory: URL? = nil, store: TokenStore = TokenStore()) {
        owner = { store.string(.vuse) }
        let caches = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        folder = caches.appendingPathComponent("onvo-response-cache", isDirectory: true)
    }

    func begin(_ key: String, scope: String) -> Ticket {
        let ticket = Ticket(scope: scope, key: key)
        if latest.count >= 128, let old = latest.keys.first { latest[old] = nil }
        latest[CacheKey(scope: scope, key: key)] = ticket.id
        return ticket
    }

    func finish(_ ticket: Ticket, data: Data?, invalidate: Bool = false) {
        let key = CacheKey(scope: ticket.scope, key: ticket.key)
        guard latest[key] == ticket.id else { return }
        latest[key] = nil
        guard invalidate || data != nil, let dir = scopeDir(ticket.scope) else { return }
        let url = dir.appendingPathComponent(hash(ticket.key)).appendingPathExtension("json")
        if invalidate { try? fm.removeItem(at: url); return }
        guard let data, data.count <= maxBytes else { return }
        // Chats and profiles are private. Nothing reads them while the phone is locked.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        writesSinceTrim += 1
        if writesSinceTrim >= trimEvery { writesSinceTrim = 0; trimIfNeeded() }
    }

    /// The last cached bytes for a key, if present and not past `maxAge`.
    func read(_ key: String, scope: String) -> Data? {
        guard let dir = scopeDir(scope) else { return nil }
        let url = dir.appendingPathComponent(hash(key)).appendingPathExtension("json")
        guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              Date().timeIntervalSince(modified) < maxAge else { return nil }
        return try? Data(contentsOf: url)
    }

    /// Drop everything (called on logout so no data survives a sign-out).
    func clearAll() {
        latest.removeAll()
        writesSinceTrim = 0
        try? fm.removeItem(at: folder)
    }

    // MARK: - Internals

    /// Logout and account switches can race a background file write.
    /// Never pick the destination from the account active at completion.
    private func scopeDir(_ scope: String) -> URL? {
        guard !scope.isEmpty, owner() == scope else { return nil }
        let dir = folder.appendingPathComponent(hash(scope), isDirectory: true)
        guard !fm.fileExists(atPath: dir.path) else { return dir }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // What the server can send again does not belong in a backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var root = folder
        try? root.setResourceValues(values)
        return dir
    }

    private func hash(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Evict oldest files once the whole cache exceeds `maxBytes`.
    private func trimIfNeeded() {
        guard let en = fm.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]) else { return }
        var files: [(url: URL, size: Int, date: Date)] = []
        var total = 0
        for case let url as URL in en {
            let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
            guard v?.isRegularFile == true else { continue }
            let size = v?.fileSize ?? 0
            files.append((url, size, v?.contentModificationDate ?? .distantPast))
            total += size
        }
        guard total > maxBytes else { return }
        for f in files.sorted(by: { $0.date < $1.date }) {
            try? fm.removeItem(at: f.url)
            total -= f.size
            if total <= maxBytes { break }
        }
    }
}
