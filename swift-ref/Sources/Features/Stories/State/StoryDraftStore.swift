import Foundation

/// A story that is not published yet, as it lies on this device.
struct SavedStory: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable, CaseIterable { case game, photo, text }

    var kind = Kind.photo
    var caption = ""
    var game: SavedGame?
    /// What lies on a game or a background. The photos have words, games and art of their own.
    var art = StoryArt()
    var roll = StoryRoll()
    var background = StoryBackground.ink
    /// How long it is meant to run.
    var days = 1

    /// A chosen background alone is no reason to keep a draft.
    var isEmpty: Bool { game == nil && roll.isEmpty && art.isEmpty && caption.allSatisfy(\.isWhitespace) }
    /// Every file it takes to draw it.
    var files: Set<String> { roll.files.union(art.photos) }
}

extension SavedStory {
    private enum CodingKeys: String, CodingKey { case kind, caption, game, art, roll, background, days }

    /// Drafts of older versions have no art.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        caption = try c.decode(String.self, forKey: .caption)
        game = try c.decodeIfPresent(SavedGame.self, forKey: .game)
        art = try c.decodeIfPresent(StoryArt.self, forKey: .art) ?? StoryArt()
        roll = try c.decode(StoryRoll.self, forKey: .roll)
        background = try c.decode(StoryBackground.self, forKey: .background)
        days = try c.decode(Int.self, forKey: .days)
    }
}

/// What lies behind a story of words. White text reads well on all of them.
enum StoryBackground: String, Codable, Sendable, CaseIterable, Identifiable {
    case ink, lemon, forest, ocean, aurora, night, candy, dusk, ember

    var id: Self { self }

    /// From top to bottom.
    var stops: [(position: Double, hex: UInt32)] {
        switch self {
        case .ink: [(0, 0x2A2F24), (0.55, 0x151812), (1, 0x060705)]
        case .lemon: [(0, 0x5E8A12), (0.45, 0x2C420C), (1, 0x0A0D06)]
        case .forest: [(0, 0x12663A), (0.5, 0x0C3A22), (1, 0x06140C)]
        case .ocean: [(0, 0x1D5FA8), (0.5, 0x10356A), (1, 0x070F1E)]
        case .aurora: [(0, 0x0C2B3E), (0.5, 0x14214A), (1, 0x0B0820)]
        case .night: [(0, 0x141238), (0.6, 0x0B0A22), (1, 0x04040C)]
        case .candy: [(0, 0xB32D78), (0.5, 0x5D2491), (1, 0x1C0D3A)]
        case .dusk: [(0, 0xB4472E), (0.45, 0x6B2453), (1, 0x160A1C)]
        case .ember: [(0, 0x9A3A08), (0.5, 0x5C1410), (1, 0x170506)]
        }
    }

    /// Soft light over it. Places and sizes are shares of the width and the height.
    struct Light { let x, y, radius: Double; let hex: UInt32; let strength: Double }

    var lights: [Light] {
        switch self {
        case .ink: [Light(x: 0.85, y: 0.05, radius: 0.9, hex: 0x59664A, strength: 0.5)]
        case .lemon: [Light(x: 0.12, y: 0.02, radius: 1.05, hex: 0xC1FB55, strength: 0.85),
                      Light(x: 0.95, y: 0.42, radius: 0.8, hex: 0x3E9A3C, strength: 0.5)]
        case .forest: [Light(x: 0.9, y: 0.06, radius: 0.95, hex: 0x35E08B, strength: 0.55),
                       Light(x: 0.05, y: 0.5, radius: 0.8, hex: 0x1D8C78, strength: 0.5)]
        case .ocean: [Light(x: 0.1, y: 0.04, radius: 1, hex: 0x4FC3FF, strength: 0.65),
                      Light(x: 1, y: 0.45, radius: 0.9, hex: 0x3A4CE0, strength: 0.6)]
        case .aurora: [Light(x: 0.15, y: 0.12, radius: 0.95, hex: 0x2EE6A8, strength: 0.65),
                       Light(x: 0.95, y: 0.3, radius: 0.85, hex: 0x3F7BFF, strength: 0.6),
                       Light(x: 0.35, y: 0.62, radius: 0.9, hex: 0x8B3FE0, strength: 0.6)]
        case .night: [Light(x: 0.8, y: 0.1, radius: 0.8, hex: 0x5B4BFF, strength: 0.6),
                      Light(x: 0.1, y: 0.55, radius: 0.8, hex: 0x233A9E, strength: 0.5)]
        case .candy: [Light(x: 0.1, y: 0.05, radius: 1, hex: 0xFF6FA8, strength: 0.75),
                      Light(x: 1, y: 0.4, radius: 0.9, hex: 0x6A5BFF, strength: 0.65)]
        case .dusk: [Light(x: 0.85, y: 0.06, radius: 1, hex: 0xFF9A52, strength: 0.75),
                     Light(x: 0.05, y: 0.45, radius: 0.85, hex: 0xC43A86, strength: 0.55)]
        case .ember: [Light(x: 0.2, y: 0.02, radius: 1, hex: 0xFFB02E, strength: 0.75),
                      Light(x: 0.95, y: 0.4, radius: 0.8, hex: 0xE0342A, strength: 0.6)]
        }
    }
}

/// Keeps the unfinished story for a day. There is one login at a time, and so there is one
/// draft: that of another account goes.
actor StoryDraftStore {
    static let shared = StoryDraftStore()
    static let lifetime: TimeInterval = 24 * 60 * 60

    private struct File: Codable {
        /// Nil when the app started without a connection and does not know the account yet.
        var owner: String?
        var savedAt: Date
        var story: SavedStory
    }

    private let root: URL
    /// Writes come from tasks of their own and may arrive out of order.
    private var newest = 0

    init(directory: URL? = nil) {
        let support = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        root = support.appendingPathComponent("onvo-story-draft", isDirectory: true)
    }

    /// - Parameter account: nil while the app does not know who is signed in.
    func load(for account: String?, now: Date = Date()) -> (story: SavedStory, photos: [String: Data])? {
        guard var file = read() else { return nil }
        let isForeign = file.owner != nil && account != nil && file.owner != account
        guard !isForeign, now.timeIntervalSince(file.savedAt) < Self.lifetime else {
            clear()
            return nil
        }
        var photos: [String: Data] = [:]
        for id in file.story.files { photos[id] = try? Data(contentsOf: self.file(of: id)) }
        for photo in file.story.roll.photos where photos[photo.id] == nil { file.story.roll.remove(photo.id) }
        return file.story.isEmpty ? nil : (file.story, photos)
    }

    /// - Parameters:
    ///   - photos: those that are new, by their IDs. The files of the others are there already.
    ///   - turn: a number that grows with every write. A late older one is dropped.
    /// - Returns: false when it was dropped, and the new photos with it.
    @discardableResult
    func save(_ story: SavedStory, photos: [String: Data], for account: String?, turn: Int, now: Date = Date()) -> Bool {
        guard turn > newest else { return false }
        newest = turn
        guard !story.isEmpty,
              let data = try? JSONEncoder().encode(File(owner: account ?? read()?.owner, savedAt: now, story: story)) else {
            clear()
            return true
        }
        try? FileManager.default.createDirectory(at: photoFolder, withIntermediateDirectories: true)
        let kept = Set(story.files.map { file(of: $0).lastPathComponent })
        for old in (try? FileManager.default.contentsOfDirectory(at: photoFolder, includingPropertiesForKeys: nil)) ?? []
        where !kept.contains(old.lastPathComponent) {
            try? FileManager.default.removeItem(at: old)
        }
        for (id, photo) in photos where story.files.contains(id) { try? photo.write(to: file(of: id), options: .atomic) }
        try? data.write(to: textFile, options: .atomic)
        #if os(iOS)
        // A draft belongs to this device, not to its backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var place = root
        try? place.setResourceValues(values)
        #endif
        return true
    }

    /// The story is out or thrown away. Writes that are still on their way are for nobody, but
    /// what was written after this turn is another story and stays.
    func remove(turn: Int) {
        guard turn > newest else { return }
        newest = turn
        clear()
    }

    private func clear() { try? FileManager.default.removeItem(at: root) }

    private var textFile: URL { root.appendingPathComponent("story.json") }
    private var photoFolder: URL { root.appendingPathComponent("photos", isDirectory: true) }
    private func file(of photo: String) -> URL { photoFolder.appendingPathComponent(photo + ".jpg") }

    private func read() -> File? {
        (try? Data(contentsOf: textFile)).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }
}
