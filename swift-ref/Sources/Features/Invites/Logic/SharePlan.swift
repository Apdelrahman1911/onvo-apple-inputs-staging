import Foundation

/// How a game or a room can be shared: as a card, or only as an address in a text.
///
/// The server takes cards of Store games and of public rooms with a free seat. Everything
/// else still reaches people, because its address always works for whoever has it.
struct SharePlan: Equatable, Sendable {
    /// What is known about the room. All false until its first answer is there.
    struct RoomFacts: Equatable, Sendable {
        let id: String
        /// Nil while nobody knows if the room is public.
        var isListed: Bool?
        var isLocked = false
        var isFull = false
        var requiresCode = false
        var allowsGuests = true
        /// This person can change the room from here.
        var isMine = false
    }

    enum Note: Equatable, Sendable { case locked, full, unlisted, linkOnly, code, accountOnly }

    let game: String
    /// Has rooms and is in the Store, so people can answer an invitation to it.
    let offersInvite: Bool
    let room: RoomFacts?
    /// What the person chose under "Share as". Only counts when there is a choice.
    let wantsInvite: Bool

    init(game: String, isMultiplayer: Bool, room: RoomFacts? = nil, wantsInvite: Bool = true) {
        self.game = game
        self.room = room
        self.wantsInvite = wantsInvite
        offersInvite = isMultiplayer && room == nil && !GameID.isLink(game)
    }

    var isLinkGame: Bool { GameID.isLink(game) }

    var kind: GameShareKind {
        if room != nil { return .room }
        return offersInvite && wantsInvite ? .invite : .game
    }

    /// The server takes a card of it. If not, people get the address as text.
    var takesCard: Bool {
        guard !isLinkGame else { return false }
        guard let room else { return true }
        return room.isListed == true && !room.isLocked && !room.isFull
    }

    /// The most important thing to know before sharing.
    var note: Note? {
        if let room {
            if room.isLocked, room.isMine { return .locked }
            if room.isFull { return .full }
            if room.isListed == false, !isLinkGame { return .unlisted }
        }
        if isLinkGame { return .linkOnly }
        if let room {
            if room.requiresCode { return .code }
            if !room.allowsGuests { return .accountOnly }
        }
        return nil
    }

    // MARK: What people get

    func address(site: URL = OnvoConfig.webBaseURL) -> URL {
        let games = site.appendingPathComponent("games")
        if let room {
            return games.appendingPathComponent(game).appendingPathComponent("rooms").appendingPathComponent(room.id)
        }
        if isLinkGame { return games.appendingPathComponent("share").appendingPathComponent(game) }
        let page = games.appendingPathComponent(game)
        guard kind == .invite, var parts = URLComponents(url: page, resolvingAgainstBaseURL: false) else { return page }
        parts.queryItems = [URLQueryItem(name: "invite", value: "1")]
        return parts.url ?? page
    }

    /// The text of the message. An address stays its last word, because that is where every
    /// client looks for one to turn into a card.
    func text(_ message: String, site: URL = OnvoConfig.webBaseURL) -> String {
        takesCard ? message.trimmed(to: DirectMessageDraft.maxLength) : plain(message, site: site)
    }

    private func plain(_ message: String, site: URL = OnvoConfig.webBaseURL) -> String {
        let address = address(site: site).absoluteString
        let message = message.trimmed(to: DirectMessageDraft.maxLength - address.apiLength - 1)
        return message.isEmpty ? address : message + "\n" + address
    }

    /// The message with what is attached to it. Without the card only the words go out, and nil means that nothing is left.
    func parcel(_ words: String, card: GameRef?) -> RecipientsModel.Parcel? {
        guard let card else {
            let words = words.trimmed(to: DirectMessageDraft.maxLength)
            return words.isEmpty ? nil : RecipientsModel.Parcel(text: words)
        }
        return RecipientsModel.Parcel(text: text(words), game: takesCard ? card : nil, plain: takesCard ? plain(words) : nil)
    }

    /// What the message field starts with. A private game is sent as its address alone.
    var messageKey: String? {
        switch kind {
        case .room: "invite.message.room"
        case .invite: "invite.message.play"
        case .game: isLinkGame ? nil : "invite.message.game"
        }
    }
}
