import Foundation

/// The games on disk, by the digest of their release. The modification date is the last play.
///
///     <digest>.bundle    a game of the older kind, one text
///     <digest>.game/     a game with files: `list`, `content`, and `seal`, the digest of both
///     .<id>.draft        something unfinished
struct GameShelf: Sendable {
    let directory: URL
    /// Bytes to keep.
    let capacity: Int
    let now: @Sendable () -> Date
    /// Bytes that are free on the disk, when the system tells.
    let freeBytes: @Sendable () -> Int?

    /// Left to the phone when a game is about to fill it.
    private static let reserve = 50 << 20

    // MARK: Bundles

    /// The bytes when they are still the ones that were stored. A damaged file is removed.
    func readBundle(_ digest: String) -> Data? {
        let file = bundleURL(digest)
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard SHA256Digest.hex(data) == digest else {
            remove(file)
            return nil
        }
        return data
    }

    func writeBundle(_ data: Data, digest: String) throws {
        try AtomicFile.write(data, to: bundleURL(digest))
        touch(digest)
    }

    // MARK: Files

    /// A folder for a game that is on its way. It shows up as a game only through `publish`.
    func makeDraft() throws -> URL {
        let draft = directory.appendingPathComponent(".\(UUID().uuidString).draft", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true)
        } catch { throw Self.writeFailure(error) }
        return draft
    }

    /// Where a draft keeps the bytes of its files.
    func contentURL(in folder: URL) -> URL { folder.appendingPathComponent("content") }

    /// Starts the seal. The files' bytes come after their list.
    func beginSeal(of files: [GameArchive.File]) throws -> SHA256Hasher {
        var seal = SHA256Hasher()
        seal.update(try Self.encode(files))
        return seal
    }

    /// Turns a finished draft into a game, all at once.
    func publish(_ draft: URL, files: [GameArchive.File], seal: SHA256Hasher, digest: String) throws {
        do {
            try Self.encode(files).write(to: listURL(in: draft))
            try Data(seal.finalize().utf8).write(to: sealURL(in: draft))
        } catch { throw Self.writeFailure(error) }
        let game = gameURL(digest)
        remove(game)
        guard rename(draft.path, game.path) == 0 else { throw PlayError("storage_unavailable") }
        touch(digest)
    }

    /// The files when nothing about them has changed. A damaged game is removed.
    func openGame(_ digest: String) -> InstalledGame? {
        let folder = gameURL(digest)
        guard FileManager.default.fileExists(atPath: folder.path) else { return nil }
        do {
            let encoded = try Data(contentsOf: listURL(in: folder))
            let files = try JSONDecoder().decode([GameArchive.File].self, from: encoded)
            let content = try ReadableFile(contentURL(in: folder))
            var seal = SHA256Hasher()
            seal.update(encoded)
            try content.forEachChunk(of: 1 << 20) { seal.update($0) }
            guard try seal.finalize() == String(contentsOf: sealURL(in: folder), encoding: .utf8) else { throw PlayError("wrong_release") }
            return try InstalledGame(files, in: content)
        } catch {
            remove(folder)
            return nil
        }
    }

    // MARK: Keeping order

    func contains(_ digest: String) -> Bool {
        [bundleURL(digest), gameURL(digest)].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    func touch(_ digest: String) {
        for file in [bundleURL(digest), gameURL(digest)] {
            try? FileManager.default.setAttributes([.modificationDate: now()], ofItemAtPath: file.path)
        }
    }

    func size(_ digest: String) -> Int? { games().first { $0.digest == digest }?.size }

    /// - Returns: whether nothing of the game is left.
    func remove(_ digest: String) -> Bool {
        remove(bundleURL(digest))
        remove(gameURL(digest))
        return !contains(digest)
    }

    func usage() -> Int { games().reduce(0) { $0 + $1.size } }

    func clear(except kept: Set<String>) {
        for game in games() where !kept.contains(game.digest) { remove(game.url) }
    }

    /// Unfinished work of an app that was stopped. Call it before anything new begins.
    func removeDrafts() {
        for file in contents(of: directory) where file.pathExtension == "draft" { remove(file) }
    }

    /// Removes the games played least recently until the rest fits.
    func evict(keeping kept: Set<String>) {
        let all = games()
        var total = all.reduce(0) { $0 + $1.size }
        for game in all.sorted(by: { $0.played < $1.played }) where total > capacity && !kept.contains(game.digest) {
            remove(game.url)
            total -= game.size
        }
    }

    /// Makes sure that a download can end well before it begins, if need be with the space of
    /// games played long ago. They stay when even all of them would not be enough.
    /// - Parameter kept: games that may not go. Nil keeps every game.
    func makeRoom(for bytes: Int, keeping kept: Set<String>?) throws {
        // Zero is also what the system says when it does not know.
        guard let free = freeBytes(), free > 0 else { return }
        var missing = bytes + Self.reserve - free
        guard missing > 0 else { return }
        let old = kept.map { kept in games().filter { !kept.contains($0.digest) } } ?? []
        guard old.reduce(0, { $0 + $1.size }) >= missing else { throw PlayError("storage_full") }
        for game in old.sorted(by: { $0.played < $1.played }) where missing > 0 {
            remove(game.url)
            missing -= game.size
        }
    }

    private func games() -> [(url: URL, digest: String, size: Int, played: Date)] {
        contents(of: directory).filter { ["bundle", "game"].contains($0.pathExtension) }.map { url in
            let parts = url.pathExtension == "game" ? contents(of: url) : [url]
            let size = parts.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            let played = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return (url, url.deletingPathExtension().lastPathComponent, size, played ?? .distantPast)
        }
    }

    private func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    private func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }
    private func bundleURL(_ digest: String) -> URL { directory.appendingPathComponent(digest + ".bundle") }
    private func gameURL(_ digest: String) -> URL { directory.appendingPathComponent(digest + ".game", isDirectory: true) }
    private func listURL(in folder: URL) -> URL { folder.appendingPathComponent("list") }
    private func sealURL(in folder: URL) -> URL { folder.appendingPathComponent("seal") }

    private static func encode(_ files: [GameArchive.File]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(files)
    }

    /// Foundation's word for a full disk, or for anything else that kept it from writing.
    static func writeFailure(_ error: any Error) -> PlayError {
        if let error = error as? PlayError { return error }
        let isFull = (error as? CocoaError)?.code == .fileWriteOutOfSpace || (error as? POSIXError)?.code == .ENOSPC
        return PlayError(isFull ? "storage_full" : "storage_unavailable")
    }

    /// What the volume of `directory` can take for something the person asked for.
    static func freeBytes(at directory: URL) -> Int? {
        // The folder itself may not exist yet.
        let folder = directory.deletingLastPathComponent()
        #if canImport(Darwin)
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map(Int.init)
        #else
        return (try? FileManager.default.attributesOfFileSystem(forPath: folder.path)[.systemFreeSize] as? NSNumber)?.intValue
        #endif
    }
}
