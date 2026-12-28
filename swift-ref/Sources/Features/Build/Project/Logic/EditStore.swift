import Foundation

/// Keeps edits and the pictures picked for them on this phone until they are saved, so that
/// nothing typed is lost when the app ends. One folder for each account and game.
actor EditStore {
    private let root: URL
    private let folder: URL
    private let files = FileManager.default

    /// The folder for a login whose account the app does not know yet, because it started offline.
    /// Accounts are numbers, so it never belongs to one.
    private static let unowned = "guest"

    /// - Parameter account: nil as long as it is not known.
    init(root: URL = EditStore.applicationSupport, account: String?) {
        self.root = root
        folder = root.appendingPathComponent(account.map(Self.safe) ?? Self.unowned, isDirectory: true)
    }

    private static let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Build", isDirectory: true)

    /// Names from outside never become a way to another folder.
    private static func safe(_ name: String) -> String {
        String(name.unicodeScalars.map { scalar in
            scalar.isASCII && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil || "-_.".unicodeScalars.contains(scalar))
                ? Character(scalar) : "_"
        }).replacingOccurrences(of: "..", with: "_")
    }

    private func folder(of game: String) -> URL { folder.appendingPathComponent(Self.safe(game), isDirectory: true) }
    private func list(of game: String) -> URL { folder(of: game).appendingPathComponent("edits.json") }

    nonisolated func picture(_ file: String, of game: String) -> URL {
        folder.appendingPathComponent(Self.safe(game), isDirectory: true).appendingPathComponent(Self.safe(file))
    }

    func load(_ game: String) -> ProjectEdits? {
        guard let data = try? Data(contentsOf: list(of: game)),
              var edits = try? JSONDecoder().decode(ProjectEdits.self, from: data) else { return nil }
        // A picture that did not make it to the disk can not be saved either.
        edits.artwork.removeAll { art in
            if case .picked(let file) = art.source { return !files.fileExists(atPath: picture(file, of: game).path) }
            return false
        }
        return edits.hasChanges ? edits : nil
    }

    func save(_ edits: ProjectEdits) throws {
        try files.createDirectory(at: folder(of: edits.id), withIntermediateDirectories: true)
        try JSONEncoder().encode(edits).write(to: list(of: edits.id), options: .atomic)
    }

    /// The edits are taken back. The pictures stay, because an Undo may still ask for them.
    func forget(_ game: String) { try? files.removeItem(at: list(of: game)) }

    /// Returns the name for `Artwork.Source.picked`.
    func add(picture data: Data, to game: String) throws -> String {
        try files.createDirectory(at: folder(of: game), withIntermediateDirectories: true)
        let name = UUID().uuidString.lowercased() + ".jpg"
        try data.write(to: folder(of: game).appendingPathComponent(name), options: .atomic)
        return name
    }

    func remove(_ game: String) { try? files.removeItem(at: folder(of: game)) }

    /// Everything that waits here, for the marks in the list. Removes what nobody can need any
    /// more, so call it only before a page is open.
    func all() -> [ProjectEdits] {
        ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).compactMap { game in
            guard let edits = load(game) else {
                remove(game)
                return nil
            }
            for name in (try? files.contentsOfDirectory(atPath: folder(of: game).path)) ?? []
            where name != "edits.json" && !edits.pickedFiles.contains(name) {
                try? files.removeItem(at: folder(of: game).appendingPathComponent(name))
            }
            return edits
        }
    }

    /// Now the account is known. What was typed before belongs to it, and is newer than its own copy.
    func adoptUnowned() {
        let old = root.appendingPathComponent(Self.unowned, isDirectory: true)
        guard old != folder else { return }
        for game in (try? files.contentsOfDirectory(atPath: old.path)) ?? [] {
            let source = old.appendingPathComponent(game, isDirectory: true), target = folder.appendingPathComponent(game, isDirectory: true)
            guard files.fileExists(atPath: source.appendingPathComponent("edits.json").path) else { continue }
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            try? files.removeItem(at: target)
            try? files.moveItem(at: source, to: target)
        }
    }

    /// Signed out.
    func removeEverything() { try? files.removeItem(at: root) }

    /// The next person on this phone gets nothing of the last one.
    func removeOtherAccounts() {
        for name in (try? files.contentsOfDirectory(atPath: root.path)) ?? [] where name != folder.lastPathComponent {
            try? files.removeItem(at: root.appendingPathComponent(name))
        }
    }
}
