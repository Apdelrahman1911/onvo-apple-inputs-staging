import Foundation
import CryptoKit

/// Disk cache of raw successful API response envelopes, namespaced per user
/// (`vuse` / `anon_vuse`). Used ONLY as an offline fallback by `APIClient` when a
/// cacheable GET fails with a *connectivity* error — never while online, and a
/// successful response always overwrites it. Wiped on logout. Stores verbatim
/// server bytes (no derived/optimistic data), so it can never diverge from the
/// source of truth.
actor ResponseCache {
    static let shared = ResponseCache()

    private let fm = FileManager.default
    private let root: URL
    /// Soft cap on total cache size; oldest files are evicted past this.
    private let maxBytes = 6 * 1024 * 1024
    /// Never serve cache older than this (avoid showing ancient data).
    private let maxAge: TimeInterval = 14 * 24 * 60 * 60
    /// Trim is O(cache size) — amortize it across writes instead of every write.
    private var writesSinceTrim = 0
    private let trimEvery = 25

    init() {
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        root = caches.appendingPathComponent("onvo-response-cache", isDirectory: true)
    }

    /// Persist the raw response bytes for a cacheable request (fire-and-forget).
    func write(_ key: String, _ data: Data) {
        let dir = scopeDir()
        try? data.write(to: dir.appendingPathComponent(hash(key)).appendingPathExtension("json"), options: .atomic)
        writesSinceTrim += 1
        if writesSinceTrim >= trimEvery { writesSinceTrim = 0; trimIfNeeded() }
    }

    /// The last cached bytes for a key, if present and not past `maxAge`.
    func read(_ key: String) -> Data? {
        let url = scopeDir().appendingPathComponent(hash(key)).appendingPathExtension("json")
        guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              Date().timeIntervalSince(modified) < maxAge else { return nil }
        return try? Data(contentsOf: url)
    }

    /// Drop everything (called on logout so no data survives a sign-out).
    func clearAll() {
        try? fm.removeItem(at: root)
    }

    // MARK: - Internals

    /// Per-identity subdirectory so a guest's and a user's caches never mix.
    private func scopeDir() -> URL {
        let store = TokenStore()
        let scope = store.string(.vuse) ?? store.string(.anonVuse) ?? "guest"
        let dir = root.appendingPathComponent(hash(scope), isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func hash(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Evict oldest files once the whole cache exceeds `maxBytes`.
    private func trimIfNeeded() {
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]) else { return }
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
