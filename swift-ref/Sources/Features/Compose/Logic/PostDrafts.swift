import Foundation

/// A post that is not published yet, as it lies on this device.
struct SavedPost: Codable, Equatable, Sendable {
    enum Card: Codable, Equatable, Sendable {
        /// The picture is in a file of its own.
        case photo
        case game(SavedGame)
        case catalog(CatalogPick)
    }

    var text = ""
    var audience = PostVisibility.public
    var topic: Category?
    var card: Card?

    /// An audience or a topic alone is no reason to keep a draft.
    var isEmpty: Bool { card == nil && text.allSatisfy(\.isWhitespace) }
}

/// Keeps the unfinished post in a file, so that neither a crash nor an empty battery costs a
/// text. There is one login at a time, and so there is one draft: that of another account goes.
actor PostDrafts {
    static let shared = PostDrafts()

    private struct File: Codable {
        /// Nil when the app started without a connection and does not know the account yet.
        var owner: String?
        var post: SavedPost
    }

    private let root: URL
    /// Writes come from tasks of their own and may arrive out of order.
    private var newest = 0

    init(directory: URL? = nil) {
        let support = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        root = support.appendingPathComponent("onvo-draft", isDirectory: true)
    }

    /// - Parameter account: nil while the app does not know who is signed in.
    func load(for account: String?) -> (post: SavedPost, photo: Data?)? {
        guard var file = read() else { return nil }
        if let owner = file.owner, let account, owner != account {
            try? FileManager.default.removeItem(at: root)
            return nil
        }
        var photo: Data?
        if file.post.card == .photo {
            photo = try? Data(contentsOf: photoFile)
            if photo == nil { file.post.card = nil }
        }
        return file.post.isEmpty ? nil : (file.post, photo)
    }

    /// - Parameters:
    ///   - photo: only when it is new. Nil keeps the file that is there.
    ///   - turn: a number that grows with every write. A late older one is dropped.
    func save(_ post: SavedPost, photo: Data?, for account: String?, turn: Int) {
        guard turn > newest else { return }
        newest = turn
        guard !post.isEmpty, let data = try? JSONEncoder().encode(File(owner: account ?? read()?.owner, post: post)) else {
            try? FileManager.default.removeItem(at: root)
            return
        }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if post.card != .photo {
            try? FileManager.default.removeItem(at: photoFile)
        } else if let photo {
            try? photo.write(to: photoFile, options: .atomic)
        }
        try? data.write(to: textFile, options: .atomic)
        #if os(iOS)
        // "It stays on this device" has to be true for backups too.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var place = root
        try? place.setResourceValues(values)
        #endif
    }

    /// The post is out, or thrown away, or its author signed out. Writes that are still on
    /// their way are for nobody.
    func remove(turn: Int) {
        newest = max(newest, turn)
        try? FileManager.default.removeItem(at: root)
    }

    private var textFile: URL { root.appendingPathComponent("post.json") }
    private var photoFile: URL { root.appendingPathComponent("photo.jpg") }

    private func read() -> File? {
        (try? Data(contentsOf: textFile)).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }
}

/// The order of writes to `PostDrafts`.
@MainActor
enum DraftTurn {
    private static var last = 0

    static func next() -> Int {
        last += 1
        return last
    }
}
