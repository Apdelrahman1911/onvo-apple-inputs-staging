import Foundation
import OnvoPlay

/// The form for a room that is opened outside the player: `RoomDraft` with the rules of the
/// app around it. Nothing here is refused by the service later.
struct NewRoomForm: Equatable {
    let isLink: Bool
    let title: String
    var draft: RoomDraft
    /// Whether the profile shows the public rooms of this member from now on. Nil when that was decided before.
    var showsOnProfile: Bool?

    init(title: String, capacity: Int, minPlayers: Int, allowsGuests: Bool, isLink: Bool) {
        self.isLink = isLink
        self.title = title
        draft = RoomDraft(limits: .init(title: title, capacity: capacity, minPlayers: minPlayers, allowsGuests: allowsGuests))
        draft.name = title.trimmed(to: GameLimits.roomName)
    }

    init(_ game: Game) {
        self.init(title: game.title, capacity: game.capacity, minPlayers: game.minPlayers, allowsGuests: game.allowsGuests,
                  isLink: game.isLink)
    }

    var hasName: Bool { draft.name.fits(GameLimits.roomName) }
    var hasCode: Bool { draft.visibility != .code || GameLimits.isRoomCode(draft.code) }
    var isReady: Bool { hasName && hasCode && draft.isNicknameValid }

    /// Typing stops at the limit of the service, which counts like JavaScript: an emoji is two or more.
    mutating func rename(_ text: String) {
        guard text.apiLength > GameLimits.roomName else { return draft.name = text }
        var length = 0
        draft.name = String(text.prefix { character in
            length += character.utf16.count
            return length <= GameLimits.roomName
        })
    }

    mutating func toggle(country: String) {
        if let place = draft.countries.firstIndex(of: country) {
            draft.countries.remove(at: place)
        } else if draft.countries.count < GameLimits.roomCountries {
            draft.countries.append(country)
        }
    }

    /// The same form for another game. Choices stay, what depended on the last game does not.
    func moved(to game: Game) -> NewRoomForm {
        var next = NewRoomForm(game)
        let isOwnName = draft.name != title.trimmed(to: GameLimits.roomName)
        if isOwnName { next.draft.name = draft.name }
        if draft.visibility == .code { next.draft.visibility = .code } else if !next.isLink, !isLink { next.draft.visibility = draft.visibility }
        next.draft.code = draft.code
        next.draft.approval = draft.approval
        next.draft.countries = draft.countries
        next.draft.anonymous = draft.anonymous
        next.draft.nickname = draft.nickname
        next.draft.guests = draft.guests
        next.draft.chat = draft.chat
        next.draft.voice = draft.voice
        next.draft.direct = draft.direct
        next.showsOnProfile = showsOnProfile
        return next
    }

    /// - Parameter voiceIncluded: nil when nobody knows the plan. The service decides then.
    func options(voiceIncluded: Bool?) -> RoomOptions {
        // The name is never blank, so the suffix for nameless rooms is not used.
        draft.options(voiceIncluded: voiceIncluded, suffix: "")
    }

    func hintKey(for visibility: RoomDraft.Visibility) -> String {
        switch visibility {
        case .link: "rooms.setup.link.hint"
        case .listed: isLink ? "rooms.setup.gamePage.hint" : "rooms.setup.public.hint"
        case .code: "rooms.setup.code.hint"
        }
    }

    func titleKey(for visibility: RoomDraft.Visibility) -> String {
        switch visibility {
        case .link: "rooms.setup.link"
        case .listed: isLink ? "rooms.setup.gamePage" : "rooms.setup.public"
        case .code: "rooms.setup.code"
        }
    }
}
