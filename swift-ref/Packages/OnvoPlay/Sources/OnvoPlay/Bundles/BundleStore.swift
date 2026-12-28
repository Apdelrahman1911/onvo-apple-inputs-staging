import Foundation

/// A game that is ready to run. Either form was checked against the digest of its release.
public enum GameContent: Sendable {
    /// One text: a script, or a website with its files inside.
    case bundle(Data)
    /// Files on the disk of this device.
    case files(InstalledGame)
}

/// Downloaded games, kept by the SHA-256 of their release. A game is checked when it is
/// written and again before it runs, so a damaged or swapped file is never executed.
public actor BundleStore {
    private struct Waiter {
        let continuation: CheckedContinuation<GameContent, any Error>
        let progress: (@Sendable (Double) -> Void)?
    }

    /// One download and everybody who waits for it.
    private struct Flight {
        let id = UUID()
        /// It keeps to stricter rules than a player who waits.
        let isAhead: Bool
        var task: Task<Void, Never>?
        var waiters: [UUID: Waiter] = [:]
        var fraction = 0.0
    }

    private struct OpenGame { weak var files: InstalledGame? }

    private typealias Work = @Sendable (GameDownload, @escaping @Sendable (Double) -> Void) async throws -> GameContent

    private let web: URL
    private let shelf: GameShelf
    private let limits: GameDownload.Limits
    private var flights: [String: Flight] = [:]
    /// Games whose files somebody holds. They run, or are about to.
    private var open: [String: OpenGame] = [:]
    /// Games that are being read and checked. Whoever wants the same one waits for the same result.
    private var opening: [String: Task<InstalledGame?, Never>] = [:]
    private var hasTidied = false
    /// The last bundle handed in for a game without a digest. It is never written to disk,
    /// because nothing could prove later that the file is still the same.
    private var unverified: (game: String, bundle: Data)?

    /// - Parameters:
    ///   - directory: inside Caches, so the system may reclaim it.
    ///   - capacity: bytes to keep. The games played least recently go first.
    ///   - web: origin of the ONVO site, the fallback source for published games.
    public init(directory: URL, capacity: Int, web: URL) {
        self.init(directory: directory, capacity: capacity, web: web, limits: .init(), now: { Date() },
                  freeBytes: { GameShelf.freeBytes(at: directory) })
    }

    init(directory: URL, capacity: Int, web: URL, limits: GameDownload.Limits, now: @escaping @Sendable () -> Date,
         freeBytes: @escaping @Sendable () -> Int?) {
        self.web = web
        self.limits = limits
        shelf = GameShelf(directory: directory, capacity: capacity, now: now, freeBytes: freeBytes)
    }

    // MARK: Games

    /// A published game: from disk, from the edge, or from the ONVO site.
    /// - Parameter progress: from 0 to 1 while downloading, when the size is known.
    public func content(for game: PlayGame, progress: (@Sendable (Double) -> Void)? = nil) async throws -> GameContent {
        if let stored = try await stored(game) { return stored }
        return try await download(Self.key(game), progress: progress, work: published(game))
    }

    /// A private build, whose description came with the answer of the API.
    public func content(of archive: GameArchive, for game: PlayGame,
                        progress: (@Sendable (Double) -> Void)? = nil) async throws -> GameContent {
        let digest = archive.digest
        guard game.sha256 == nil || game.sha256 == digest else { throw PlayError("wrong_release") }
        if let stored = try await stored(digest) { return stored }
        return try await download(digest, progress: progress) { [self] download, progress in
            try await install(archive, digest: digest, with: download, progress: progress)
        }
    }

    /// The game when it is on this device and undamaged.
    public func stored(_ game: PlayGame) async throws -> GameContent? {
        guard let digest = game.sha256 else {
            return unverified.flatMap { $0.game == Self.key(game) ? .bundle($0.bundle) : nil }
        }
        return try await stored(digest)
    }

    private func stored(_ digest: String) async throws -> GameContent? {
        guard !Task.isCancelled else { throw PlayError.cancelled }
        // The digest names a file as well.
        guard SHA256Digest.isValid(digest) else { throw PlayError("wrong_release") }
        shelf.touch(digest)
        if let files = open[digest]?.files { return .files(files) }
        if let bundle = shelf.readBundle(digest) { return .bundle(bundle) }
        let files = await openGame(digest)
        guard !Task.isCancelled else { throw PlayError.cancelled }
        return files.map { .files($0) }
    }

    /// One reader for each game: a second one could find a damaged copy after the first has
    /// already replaced it, and remove the new one.
    private func openGame(_ digest: String) async -> InstalledGame? {
        let task = opening[digest] ?? Task {
            defer { opening[digest] = nil }
            let files = await Self.openGame(digest, on: shelf)
            if let files { open[digest] = OpenGame(files: files) }
            return files
        }
        opening[digest] = task
        return await task.value
    }

    /// Reads up to 512 MiB, so it leaves the actor free.
    private nonisolated static func openGame(_ digest: String, on shelf: GameShelf) async -> InstalledGame? {
        shelf.openGame(digest)
    }

    /// Keeps a bundle that arrived another way, such as inside a private play link.
    /// Without a digest it is only remembered until the next one.
    public func store(_ bundle: Data, for game: PlayGame) async throws {
        guard bundle.count <= limits.bundle else { throw PlayError("too_large") }
        guard let digest = game.sha256 else {
            unverified = (Self.key(game), bundle)
            return
        }
        guard SHA256Digest.hex(bundle) == digest else { throw PlayError("wrong_release") }
        do { try write(bundle, digest: digest) } catch { throw GameShelf.writeFailure(error) }
    }

    public func contains(_ game: PlayGame) -> Bool {
        game.sha256.map { SHA256Digest.isValid($0) && shelf.contains($0) } ?? false
    }

    /// Downloads ahead of time, unless the game is large. The system only lets this use
    /// networks without a data limit. Errors are ignored; a later `content(for:)` tries again.
    public func prefetch(_ game: PlayGame) async {
        guard let digest = game.sha256, SHA256Digest.isValid(digest), !contains(game) else { return }
        _ = try? await download(digest, isAhead: true, progress: nil, work: published(game))
    }

    public func usage() -> Int { shelf.usage() }

    /// The bytes this game takes on the disk. Nil when it is not stored.
    public func size(of game: PlayGame) -> Int? {
        game.sha256.flatMap { SHA256Digest.isValid($0) ? shelf.size($0) : nil }
    }

    /// Removes one game. The player's saves are kept elsewhere and stay.
    /// - Returns: false when it is still there, because its files are in use or on their way.
    @discardableResult
    public func remove(_ game: PlayGame) -> Bool {
        guard let digest = game.sha256, SHA256Digest.isValid(digest) else { return true }
        guard !running.contains(digest), flights[digest] == nil else { return false }
        return shelf.remove(digest)
    }

    /// Removes everything except games that are running.
    public func clear() {
        shelf.clear(except: running)
        unverified = nil
    }

    private var running: Set<String> { Set(open.filter { $0.value.files != nil }.keys).union(opening.keys) }

    // MARK: Getting a game

    private func published(_ game: PlayGame) -> Work {
        { [self] download, progress in
            switch try await download.release(of: game, progress: progress) {
            case .archive(let archive):
                return try await install(archive, digest: Self.key(game), with: download, progress: progress)
            case .bundle(let bundle):
                // A full disk must not keep anyone from playing.
                if let digest = game.sha256 { try? await write(bundle, digest: digest) }
                return .bundle(bundle)
            }
        }
    }

    private func install(_ archive: GameArchive, digest: String, with download: GameDownload,
                         progress: @escaping @Sendable (Double) -> Void) async throws -> GameContent {
        let files = try await download.install(archive, digest: digest, keeping: running, progress: progress)
        open[digest] = OpenGame(files: files)
        shelf.evict(keeping: running)
        return .files(files)
    }

    private func write(_ bundle: Data, digest: String) throws {
        tidy()
        try shelf.writeBundle(bundle, digest: digest)
        shelf.evict(keeping: running.union([digest]))
    }

    private func tidy() {
        guard !hasTidied else { return }
        hasTidied = true
        shelf.removeDrafts()
    }

    // MARK: Sharing a download

    private func download(_ key: String, isAhead: Bool = false, progress: (@Sendable (Double) -> Void)?,
                          work: @escaping Work) async throws -> GameContent {
        let joinsAhead = !isAhead && flights[key]?.isAhead == true
        do {
            return try await join(key, isAhead: isAhead, progress: progress, work: work)
        } catch where joinsAhead && (error as? PlayError) != .cancelled {
            // It may have stopped because the game is large or the Wi-Fi is gone. Neither
            // matters to somebody who waits for it.
            return try await join(key, isAhead: false, progress: progress, work: work)
        }
    }

    /// Joins the download that is already running for this key, or starts one. A caller that
    /// gives up only stops the download when nobody else waits for it.
    private func join(_ key: String, isAhead: Bool, progress: (@Sendable (Double) -> Void)?,
                      work: @escaping Work) async throws -> GameContent {
        let waiter = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if flights[key] == nil { start(key, isAhead: isAhead, work: work) }
                flights[key]?.waiters[waiter] = Waiter(continuation: continuation, progress: progress)
                if let fraction = flights[key]?.fraction, fraction > 0 { progress?(fraction) }
            }
        } onCancel: {
            Task { await self.abandon(waiter, of: key) }
        }
    }

    private func start(_ key: String, isAhead: Bool, work: @escaping Work) {
        tidy()
        var flight = Flight(isAhead: isAhead)
        let id = flight.id
        let download = GameDownload(web: web, shelf: shelf, limits: limits, isAhead: isAhead)
        flight.task = Task {
            let result: Result<GameContent, any Error>
            do {
                result = .success(try await work(download) { fraction in
                    Task { await self.report(fraction, key: key, flight: id) }
                })
            } catch {
                result = .failure(error)
            }
            finish(result, key: key, flight: id)
        }
        flights[key] = flight
    }

    private func report(_ fraction: Double, key: String, flight id: UUID) {
        // Small steps are not worth a screen update, and a second source must not move the bar back.
        guard let flight = flights[key], flight.id == id, fraction >= min(1, flight.fraction + 0.01) else { return }
        guard fraction > flight.fraction else { return }
        flights[key]?.fraction = fraction
        for waiter in flight.waiters.values { waiter.progress?(fraction) }
    }

    private func finish(_ result: Result<GameContent, any Error>, key: String, flight id: UUID) {
        guard let flight = flights[key], flight.id == id else { return }
        flights[key] = nil
        for waiter in flight.waiters.values { waiter.continuation.resume(with: result) }
    }

    private func abandon(_ waiter: UUID, of key: String) {
        guard let left = flights[key]?.waiters.removeValue(forKey: waiter) else { return }
        left.continuation.resume(throwing: PlayError.cancelled)
        guard let flight = flights[key], flight.waiters.isEmpty else { return }
        flight.task?.cancel()
        flights[key] = nil
    }

    private static func key(_ game: PlayGame) -> String {
        game.sha256 ?? "\(game.id)@\(game.version.map(String.init) ?? "")"
    }
}
