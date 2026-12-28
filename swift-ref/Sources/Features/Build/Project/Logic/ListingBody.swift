import Foundation

/// Body of `PATCH games/{id}`. It sends only what changed, because the server keeps every field
/// that is left out, also ones this version of the app does not know.
///
/// `GameEdit` in Core can not carry room data.
struct ListingBody: Encodable, Sendable {
    let form: ListingForm
    private let old: ListingForm
    private let expectedUpdate: String
    private let gallery: [GameImage]?

    /// - Parameter untitled: the name of a game without one, in the main language of its page.
    init(_ edits: ProjectEdits, untitled: String) {
        var form = Self.sent(edits.form)
        if form[form.mainLanguage].title.isEmpty { form[form.mainLanguage].title = untitled }
        self.form = form
        old = Self.sent(edits.savedForm)
        expectedUpdate = edits.savedAt
        gallery = edits.isArtworkChanged ? edits.artwork.gallery(in: edits.savedImages) : nil
    }

    /// The server refuses an edit that changes nothing.
    var isEmpty: Bool { old == form && gallery == nil }

    /// A form as the server stores it: trimmed, and with one seat for a solo game.
    static func sent(_ form: ListingForm) -> ListingForm {
        var form = form
        for language in ListingLanguage.allCases {
            form[language].title = form[language].title.trimmed(to: GameLimits.title)
            form[language].description = form[language].description.trimmed(to: GameLimits.description)
        }
        if !form.isOnline { (form.capacity, form.minPlayers) = (1, 1) }
        return form
    }

    private enum CodingKeys: String, CodingKey {
        case title, description, category, online, capacity, guests, player, translations, languages, gallery
        case minPlayers = "min_players", pointerLock = "pointer_lock", defaultLocale = "default_locale"
        case expectedUpdate = "expected_update"
    }

    private struct Player: Encodable, Equatable {
        struct Collection: Encodable, Equatable { let name: String; let write: String }
        let layout: GamePlayerOptions.Layout
        let orientation: GamePlayerOptions.Orientation
        let room_start: String
        var room_data: [Collection]?

        init(_ form: ListingForm) {
            layout = form.layout
            orientation = form.orientation
            room_start = form.startsFromHostSave ? "solo" : "fresh"
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(expectedUpdate, forKey: .expectedUpdate)
        try c.encodeIfPresent(gallery, forKey: .gallery)
        // The three belong together: a translation of the main language is refused.
        let isMoved = old.mainLanguage != form.mainLanguage
        let words = form[form.mainLanguage]
        if isMoved { try c.encode(form.mainLanguage, forKey: .defaultLocale) }
        if isMoved || old[form.mainLanguage].title != words.title { try c.encode(words.title, forKey: .title) }
        if isMoved || old[form.mainLanguage].description != words.description { try c.encode(words.description, forKey: .description) }
        if isMoved || old.translation != form.translation {
            let translations = form.translation.map {
                [form.mainLanguage.other.rawValue: GameText(title: $0.title, description: $0.description)]
            }
            try c.encode(translations ?? [:], forKey: .translations)
        }

        func add<Value: Encodable & Equatable>(_ path: KeyPath<ListingForm, Value>, _ key: CodingKeys) throws {
            if old[keyPath: path] != form[keyPath: path] { try c.encode(form[keyPath: path], forKey: key) }
        }
        try add(\.category, .category)
        try add(\.isOnline, .online)
        try add(\.capacity, .capacity)
        try add(\.minPlayers, .minPlayers)
        try add(\.allowsGuests, .guests)
        try add(\.usesMouse, .pointerLock)
        if old.languages != form.languages {
            try c.encode(ListingLanguage.allCases.filter(form.languages.contains), forKey: .languages)
        }

        var player = Player(form)
        if old.collections != form.collections {
            player.room_data = form.collections.map { Player.Collection(name: $0.name, write: $0.write) }
        }
        if Player(old) != player { try c.encode(player, forKey: .player) }
    }
}
