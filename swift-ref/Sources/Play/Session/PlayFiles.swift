import Foundation
import OnvoPlay

/// Where games and their saves live on this device.
struct PlayFiles: Sendable {
    /// One store for the whole app, because two would delete each other's files.
    static let shared = PlayFiles(
        caches: .cachesDirectory.appending(path: "Games", directoryHint: .isDirectory),
        saves: .applicationSupportDirectory.appending(path: "Games", directoryHint: .isDirectory))

    /// Allow a full 512 MiB game and smaller recent games. The system empties
    /// Caches by itself when the phone runs short.
    private static let capacity = 750 << 20

    let bundles: BundleStore
    private let saves: URL

    init(caches: URL, saves: URL, web: URL = OnvoConfig.webBaseURL) {
        bundles = BundleStore(directory: caches, capacity: Self.capacity, web: web)
        self.saves = saves
    }

    func documents(for game: PlayGame, account: String?) -> DeviceDocuments {
        DeviceDocuments(directory: saves.appending(path: "Documents", directoryHint: .isDirectory),
                        bucket: Self.bucket(for: game, account: account))
    }

    func soloSave(for game: PlayGame, account: String?) -> DeviceSoloSave {
        DeviceSoloSave(directory: saves.appending(path: "Solo", directoryHint: .isDirectory),
                       bucket: Self.bucket(for: game, account: account))
    }

    /// People who share a phone do not share progress, and a private build never touches the
    /// saves of the published game.
    static func bucket(for game: PlayGame, account: String?) -> String {
        if game.isPreview { return "preview:\(game.version ?? 0):\(game.id)" }
        return (account.map { "account:" + $0 } ?? "guest") + ":" + game.id
    }
}
