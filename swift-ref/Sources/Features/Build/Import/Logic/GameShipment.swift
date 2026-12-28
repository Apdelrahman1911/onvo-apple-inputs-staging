import Foundation
import OnvoPlay

/// Makes a build out of a game with an archive on the CDN. The archive and its key are made
/// once and kept until the build exists, so every further try goes on where the last one ended,
/// and none of them can make a second build.
actor GameShipment {
    enum Step: Sendable, Equatable {
        case preparing(Double)
        case sending(Double)
        case verifying
    }

    /// The address for archives is unknown to this server, or the game is.
    struct NoPermit: Error {}

    /// The archive was refused twice, although it was made again.
    struct Unusable: Error {}

    private let game: ImportedGame
    private let api: BuildAPI
    private let cdn: GameCDN
    private let sleep: Sleep
    private let archive: URL
    private var package: PackedGame?
    /// The token inside is asked for again rather than kept while nothing is sent.
    private var permit: (game: String, value: GameUploadPermit)?

    init(_ game: ImportedGame, api: BuildAPI, cdn: GameCDN, sleep: @escaping Sleep = Pause.real) {
        self.game = game
        self.api = api
        self.cdn = cdn
        self.sleep = sleep
        archive = game.folder.place()
    }

    /// - Parameter report: arrives on any thread.
    func send(to project: String, report: @escaping @Sendable (Step) -> Void) async throws -> GameBuild {
        var packages = 1, waits = 0
        // One renewal is always fine, because the token of an earlier try may be hours old.
        var renewedAt = -2
        while true {
            let package = try await self.package(report)
            let sent = Meter()
            do {
                let permit = try await self.permit(for: package, project)
                try await cdn.transfer(archive, size: package.size, permit: permit) { bytes in
                    sent.set(bytes)
                    // The CDN checks the archive as soon as it has everything, and that is part of this call.
                    report(bytes < package.size ? .sending(Double(bytes) / Double(package.size)) : .verifying)
                }
                let build = try await api.commit(package, upload: permit.uploadId, game: project)
                forget()
                return build
            } catch GameCDN.Failure.permitEnded where sent.value > renewedAt {
                // On a slow connection a token can end several times. Each one has to bring something.
                renewedAt = sent.value
                permit = nil
            } catch where Self.needsNewPackage(error) {
                forget()
                guard packages < 2 else { throw Unusable() }
                packages += 1
            } catch let error as APIError where error.httpStatus == 409 && error.says("wait for a ready") && waits < 5 {
                waits += 1
                try await sleep(.seconds(1))
            }
        }
    }

    /// The person stopped. The archive stays, because a build may be on its way already and
    /// only the same archive finds it again.
    func pause() { permit = nil }

    /// The key and the token are of no use any more.
    func forget() {
        package = nil
        permit = nil
        try? FileManager.default.removeItem(at: archive)
    }

    private func package(_ report: @escaping @Sendable (Step) -> Void) async throws -> PackedGame {
        if let package { return package }
        report(.preparing(0))
        do {
            let made = try await PackedGame.pack(game.files.map { .init(path: $0.path, file: $0.url) }, to: archive) { report(.preparing($0)) }
            package = made
            return made
        } catch let error as PlayError {
            throw switch error.code {
            case "storage_full": ImportProblem.space
            case PlayError.validationFailed.code: ImportProblem.badPath
            default: ImportProblem.access
            }
        }
    }

    private func permit(for package: PackedGame, _ project: String) async throws -> GameUploadPermit {
        if let permit, permit.game == project { return permit.value }
        do {
            let value = try await api.permit(package, game: project)
            permit = (project, value)
            return value
        } catch let error as APIError where error.httpStatus == 404 {
            throw NoPermit()
        }
    }

    private static func needsNewPackage(_ error: any Error) -> Bool {
        if let error = error as? GameCDN.Failure { return error == .unusable }
        guard let error = error as? APIError else { return false }
        return error.httpStatus == 422 && error.says("does not match this project")
    }
}

extension APIError {
    /// The server's sentence only helps to choose one of our texts.
    func says(_ words: String) -> Bool { message.range(of: words, options: .caseInsensitive) != nil }
}

/// The last number that somebody reported from any thread.
private final class Meter: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1

    var value: Int { lock.withLock { last } }
    func set(_ value: Int) { lock.withLock { last = value } }
}
