#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// The photos of a new story in the order they will play, with what belongs to each of them.
/// One of them is on the table: its frame, words and game are the ones being changed.
struct StoryRoll: Codable, Equatable, Sendable {
    struct Photo: Codable, Equatable, Sendable, Identifiable {
        let id: String
        var caption = ""
        /// Goes out as an address at the end of the caption.
        var game: SavedGame?
        /// The whole photo over its blurred copy, not cut to the shape of the screen.
        var fits = false
        /// What is in the frame, in shares of the photo. Nil is its middle.
        var part: CGRect?
        /// What was drawn and put on it.
        var art = StoryArt()

        var link: String? { game.map { SharePlan(game: $0.id, isMultiplayer: false).address().absoluteString } }
        /// Units that are left for words. Below zero there are too many.
        var left: Int { StoryCaption.left(for: caption, besides: link) }

        /// The same photo in the same frame makes the same picture, which has to go up only once.
        var pictureID: String {
            let frame = fits ? "whole" : part.map { "\($0.minX),\($0.minY),\($0.width),\($0.height)" } ?? "middle"
            return [id, frame, art.edition].joined(separator: "/")
        }
    }

    private(set) var photos: [Photo] = []
    private(set) var selected: String?

    var count: Int { photos.count }
    var isEmpty: Bool { photos.isEmpty }

    var current: Photo? {
        get { photos.first { $0.id == selected } }
        set {
            guard let newValue, let index = index(of: newValue.id) else { return }
            photos[index] = newValue
        }
    }

    func index(of id: String) -> Int? { photos.firstIndex { $0.id == id } }

    /// Every file it takes to draw them.
    var files: Set<String> { photos.reduce(into: []) { $0.formUnion($1.art.photos.union([$1.id])) } }

    // MARK: Changing

    /// The first new one comes on the table, because it has no words yet.
    /// - Parameters:
    ///   - caption: what was written before there was a photo.
    ///   - art: what was drawn before.
    mutating func add(_ ids: [String], caption: String = "", art: StoryArt = StoryArt()) {
        let isFirst = isEmpty
        photos += ids.map { Photo(id: $0) }
        if isFirst, !isEmpty { (photos[0].caption, photos[0].art) = (caption, art) }
        selected = ids.first ?? selected
    }

    /// Another photo in the place of this one. Words, game and art stay.
    mutating func replaceCurrent(with id: String) {
        guard let old = current, let index = index(of: old.id) else { return }
        photos[index] = Photo(id: id, caption: old.caption, game: old.game, fits: old.fits, art: old.art)
        selected = id
    }

    mutating func select(_ id: String) {
        if index(of: id) != nil { selected = id }
    }

    /// The neighbor comes on the table.
    mutating func remove(_ id: String) {
        guard let index = index(of: id) else { return }
        photos.remove(at: index)
        if selected == id { selected = photos.isEmpty ? nil : photos[min(index, photos.count - 1)].id }
    }

    /// It could not be opened. What was written on it in the meantime goes to the neighbor, if there is room.
    mutating func drop(_ id: String) {
        guard let lost = photos.first(where: { $0.id == id }) else { return }
        let wasSelected = selected == id
        remove(id)
        guard wasSelected, var heir = current, heir.caption.isEmpty, heir.game == nil, heir.art.isEmpty else { return }
        heir.caption = lost.caption
        heir.game = lost.game
        heir.art = lost.art
        current = heir
    }

    mutating func move(_ id: String, to place: Int) {
        guard let index = index(of: id), photos.indices.contains(place), place != index else { return }
        photos.insert(photos.remove(at: index), at: place)
    }
}

extension StoryRoll.Photo {
    private enum CodingKeys: String, CodingKey { case id, caption, game, fits, part, art }

    /// Drafts of older versions have no art.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        caption = try c.decode(String.self, forKey: .caption)
        game = try c.decodeIfPresent(SavedGame.self, forKey: .game)
        fits = try c.decode(Bool.self, forKey: .fits)
        part = try c.decodeIfPresent(CGRect.self, forKey: .part)
        art = try c.decodeIfPresent(StoryArt.self, forKey: .art) ?? StoryArt()
    }
}
