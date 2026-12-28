import Foundation

/// The way of one game onto the device: finding out what its release is, and getting that.
/// It knows the network and the disk, but not who else wants the same game.
struct GameDownload: Sendable {
    struct Limits {
        /// Decoded bytes of an older bundle: 8 MiB of assets, plus base64 and the manifest.
        var bundle = 12 << 20
        var description = 4 << 20
        /// The largest archive that is worth loading before anybody asked for it.
        var ahead = 20 << 20
        /// Seconds a download may go without a new byte.
        var patience: TimeInterval = 15
    }

    /// What a release turned out to be.
    enum Release {
        case bundle(Data)
        case archive(GameArchive)
    }

    let web: URL
    let shelf: GameShelf
    let limits: Limits
    /// Nobody waits for the game yet.
    let isAhead: Bool

    /// The archive counts for almost all of the bar. Taking it apart is quick, but not nothing.
    private static let downloadShare = 0.95

    private var rules: BundleDownload.Rules { .init(patience: limits.patience, isAhead: isAhead) }

    /// Asks one place after the other. Which file fits the digest decides what kind of game it is.
    func release(of game: PlayGame, progress: @escaping @Sendable (Double) -> Void) async throws -> Release {
        var failure = PlayError("missing")
        for source in BundleSource.all(for: game, web: web) {
            do {
                return try await release(of: game, from: source, progress: progress)
            } catch let error as PlayError {
                guard error != .cancelled else { throw error }
                // The edge can lag behind a release or be down. The site has the last word.
                failure = error
            }
        }
        throw failure
    }

    private func release(of game: PlayGame, from source: BundleSource,
                         progress: @escaping @Sendable (Double) -> Void) async throws -> Release {
        if let digest = game.sha256 {
            do {
                let data = try await BundleDownload.fetch(source.archive, limit: limits.description, rules: rules)
                if SHA256Digest.hex(data) == digest { return .archive(try Self.archive(from: data)) }
            } catch let error as PlayError {
                // A place that does not answer has nothing else either.
                guard ["missing", "too_large"].contains(error.code) else { throw error }
            }
        }
        let data = try await BundleDownload.fetch(source.bundle, limit: limits.bundle, rules: rules, progress: progress)
        if let digest = game.sha256, SHA256Digest.hex(data) != digest { throw PlayError("wrong_release") }
        return .bundle(data)
    }

    private static func archive(from data: Data) throws -> GameArchive {
        guard let archive = try? JSONDecoder().decode(GameArchive.self, from: data) else { throw PlayError("wrong_release") }
        return archive
    }

    /// Downloads an archive, checks it and puts the game on the shelf.
    /// - Parameters:
    ///   - digest: of the release, which names the game on disk.
    ///   - kept: games that may not go to make room.
    func install(_ archive: GameArchive, digest: String, keeping kept: Set<String>,
                 progress: @escaping @Sendable (Double) -> Void) async throws -> InstalledGame {
        try archive.validate()
        guard let url = URL(string: archive.url), BundleSource.isArchiveHost(url, web: web) else { throw PlayError("wrong_release") }
        guard !isAhead || archive.size <= limits.ahead else { throw PlayError("too_large") }
        // The archive and the files lie next to each other until the last one is written.
        // No game goes for one that nobody has asked for.
        try shelf.makeRoom(for: archive.size + archive.plainBytes, keeping: isAhead ? nil : kept)

        let draft = try shelf.makeDraft()
        do {
            let packed = draft.appendingPathComponent("archive")
            try await download(archive, from: url, to: packed) { progress($0 * Self.downloadShare) }
            var seal = try shelf.beginSeal(of: archive.files)
            let content = try WritableFile(shelf.contentURL(in: draft))
            try ArchiveFile.unpack(ReadableFile(packed), key: archive.key, plainBytes: archive.plainBytes, to: content, digest: &seal) {
                progress(Self.downloadShare + $0 * (1 - Self.downloadShare))
            }
            try content.finish()
            try FileManager.default.removeItem(at: packed)
            let files = try InstalledGame(archive.files, contentAt: shelf.contentURL(in: draft))
            try shelf.publish(draft, files: archive.files, seal: seal, digest: digest)
            return files
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error is CancellationError ? PlayError.cancelled : GameShelf.writeFailure(error)
        }
    }

    private func download(_ archive: GameArchive, from url: URL, to file: URL,
                          progress: @escaping @Sendable (Double) -> Void) async throws {
        let output = try WritableFile(file)
        let digest = try await BundleDownload.fetch(url, to: output, limit: archive.size, rules: rules, progress: progress)
        guard output.count == archive.size, digest == archive.sha256 else { throw PlayError("wrong_release") }
    }
}
