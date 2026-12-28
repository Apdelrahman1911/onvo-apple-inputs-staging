import Foundation

enum ListingLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case en, ar

    var id: String { rawValue }
    var other: ListingLanguage { self == .en ? .ar : .en }
}

extension GamePlayerOptions.Layout: Encodable {}
extension GamePlayerOptions.Orientation: Encodable {}

/// One kind of shared data in the rooms of a game, and who may change it.
struct RoomCollection: Codable, Sendable, Identifiable, Hashable {
    enum Writer: String, CaseIterable, Sendable { case owner, player, group, all, host }

    static let limit = 8
    static let nameLength = 32

    /// Only for the form: the name changes while it is typed.
    var id = UUID()
    var name: String
    /// A `Writer`, or a rule this version of the app does not know and leaves alone.
    var write: String

    var isValidName: Bool {
        guard let first = name.utf8.first, (97...122).contains(first), name.utf8.count <= Self.nameLength else { return false }
        return name.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 95 || $0 == 45 }
    }

    static func == (a: RoomCollection, b: RoomCollection) -> Bool { a.name == b.name && a.write == b.write }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

/// Everything about a game page that a creator can change, apart from the pictures.
struct ListingForm: Codable, Sendable, Hashable {
    struct Words: Codable, Sendable, Hashable {
        var title = ""
        var description = ""

        var isBlank: Bool { isBlankTitle && description.allSatisfy(\.isWhitespace) }
        var isBlankTitle: Bool { title.allSatisfy(\.isWhitespace) }
    }

    var mainLanguage: ListingLanguage
    var english = Words()
    var arabic = Words()
    var category: GameCategory
    var isOnline: Bool
    var capacity: Int
    var minPlayers: Int
    var allowsGuests: Bool
    var usesMouse: Bool
    var layout: GamePlayerOptions.Layout
    var orientation: GamePlayerOptions.Orientation
    /// Rooms begin with the host's solo progress.
    var startsFromHostSave: Bool
    var collections: [RoomCollection]
    /// Languages inside the game.
    var languages: Set<ListingLanguage>

    init(_ listing: GameManifest) {
        mainLanguage = ListingLanguage(rawValue: listing.defaultLocale) ?? .en
        category = listing.category
        isOnline = listing.online
        capacity = listing.capacity
        minPlayers = listing.minPlayers
        allowsGuests = listing.guests
        usesMouse = listing.pointerLock
        layout = listing.player.layout
        orientation = listing.player.orientation
        startsFromHostSave = listing.player.roomStart == .solo
        collections = listing.player.roomData.map { RoomCollection(name: $0.name, write: $0.write) }
        languages = Set(listing.languages.compactMap(ListingLanguage.init))
        for (code, text) in listing.translations {
            if let language = ListingLanguage(rawValue: code) { self[language] = Words(title: text.title, description: text.description) }
        }
        self[mainLanguage] = Words(title: listing.title, description: listing.description)
    }

    /// A new game.
    init(language: ListingLanguage) {
        self.init(GameManifest(category: .adventure, language: language.rawValue))
    }

    subscript(language: ListingLanguage) -> Words {
        get { language == .en ? english : arabic }
        set { if language == .en { english = newValue } else { arabic = newValue } }
    }

    var translation: Words? { self[mainLanguage.other].isBlank ? nil : self[mainLanguage.other] }

    // MARK: Changes that touch several fields

    mutating func setOnline(_ value: Bool) {
        isOnline = value
        if value, capacity < GameLimits.onlineCapacity.lowerBound { capacity = 8 }
        minPlayers = min(max(minPlayers, 1), capacity)
    }

    mutating func setCapacity(_ value: Int) {
        capacity = min(max(value, GameLimits.onlineCapacity.lowerBound), GameLimits.onlineCapacity.upperBound)
        minPlayers = min(minPlayers, capacity)
    }

    /// Both texts stay where they are. Only which one stands in for the other changes.
    mutating func makeMain(_ language: ListingLanguage) {
        guard !self[language].isBlankTitle else { return }
        mainLanguage = language
    }

    // MARK: Checks

    enum Problem: Hashable, Sendable {
        /// There is a description in this language, but no name.
        case noName(ListingLanguage)
        case collectionName(UUID), sameCollection(UUID)
    }

    var problems: [Problem] {
        var found: [Problem] = []
        let translation = self[mainLanguage.other]
        if translation.isBlankTitle, !translation.isBlank { found.append(.noName(mainLanguage.other)) }
        guard isOnline else { return found }
        var seen: Set<String> = []
        for collection in collections {
            if !collection.isValidName {
                found.append(.collectionName(collection.id))
            } else if !seen.insert(collection.name).inserted {
                found.append(.sameCollection(collection.id))
            }
        }
        return found
    }

    // MARK: Two people at work

    /// These edits on top of a listing that somebody else saved in the meantime. A field that
    /// was not touched here takes the newer value.
    func moved(from old: ListingForm, to new: ListingForm) -> ListingForm {
        var result = new
        func keep<Value: Equatable>(_ path: WritableKeyPath<ListingForm, Value>) {
            if self[keyPath: path] != old[keyPath: path] { result[keyPath: path] = self[keyPath: path] }
        }
        keep(\.mainLanguage)
        keep(\.english.title)
        keep(\.english.description)
        keep(\.arabic.title)
        keep(\.arabic.description)
        keep(\.category)
        keep(\.isOnline)
        keep(\.capacity)
        keep(\.minPlayers)
        keep(\.allowsGuests)
        keep(\.usesMouse)
        keep(\.layout)
        keep(\.orientation)
        keep(\.startsFromHostSave)
        keep(\.collections)
        keep(\.languages)
        // Two halves that were fine by themselves may not fit together.
        if result.isOnline { result.setCapacity(result.capacity) }
        if result[result.mainLanguage].isBlankTitle, !result[result.mainLanguage.other].isBlankTitle {
            result.mainLanguage = result.mainLanguage.other
        }
        return result
    }
}

extension String {
    /// What a field with a limit keeps while somebody types. It never cuts an emoji in half.
    func clipped(toAPILength limit: Int) -> String {
        guard apiLength > limit else { return self }
        var length = 0
        return String(prefix { character in
            length += character.utf16.count
            return length <= limit
        })
    }
}
