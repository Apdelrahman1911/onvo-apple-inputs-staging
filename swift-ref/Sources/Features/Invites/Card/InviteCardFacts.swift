import Foundation

/// Everything one card knows at this moment, put together from the shared states.
@MainActor
struct InviteCardFacts {
    let ref: GameRef
    let place: GameCardState.Place
    let game: Game?
    let room: Room?
    /// Those in the room who show themselves.
    let people: [RoomFace]?
    let state: GameCardState
    /// Whom the invitation of a chat waits for, or who is there by now.
    let wait: (state: InviteWait, name: String)?
    /// Neither the message nor the server could say which game this is, yet.
    let isUnknown: Bool

    init(_ original: GameRef, source: InviteSource?, place: GameCardState.Place, signedIn: Bool,
         invites: InviteBoard, rooms: RoomBoard, currentRoom: String?, guest: InviteGuest? = nil, inside: [String] = [], now: Date) {
        let ref = invites.current(original, source: source)
        let invite = Self.invite(ref, source: source, place: place, signedIn: signedIn, invites: invites)
        self.ref = ref
        self.place = place
        game = invites.games.game(ref.id)

        var room: GameCardState.Lookup<Room> = .missing
        if case .ready(let answer) = invite, let id = answer.roomId ?? ref.room {
            room = Self.room(id, in: rooms.rooms[ref.id])
        } else if let id = ref.room {
            room = Self.room(id, in: rooms.rooms[ref.id])
        }
        if case .ready(let live) = room { self.room = live } else { self.room = nil }
        people = self.room.flatMap { rooms.faces[$0.id] }
        let state = GameCardState.resolve(
            ref, place: place, signedIn: signedIn, pasted: ref.version == nil, game: invites.games.release(for: ref),
            invite: invite, room: room, currentRoom: currentRoom, now: now
        )
        self.state = state
        let present = inside + (people?.map(\.username) ?? [])
        wait = guest.flatMap { guest in
            InviteWait.resolve(guest, label: state.label, inside: present, now: now).map { ($0, guest.name) }
        }
        isUnknown = game == nil && ref.title == nil
    }

    private static func invite(_ ref: GameRef, source: InviteSource?, place: GameCardState.Place, signedIn: Bool,
                               invites: InviteBoard) -> GameCardState.Lookup<RoomInvite> {
        guard let source = asksForInvite(ref, source: source, place: place, signedIn: signedIn) else { return .missing }
        return (invites.invites[source] ?? .idle).lookup
    }

    /// The invitation to read for this card. Only posts and stories have one, and only members may ask.
    static func asksForInvite(_ ref: GameRef, source: InviteSource?, place: GameCardState.Place, signedIn: Bool) -> InviteSource? {
        guard signedIn, ref.kind != .game, ref.version != nil else { return nil }
        return switch place { case .post, .story: source; default: nil }
    }

    private static func room(_ id: String, in rooms: LoadState<[Room]>?) -> GameCardState.Lookup<Room> {
        switch rooms ?? .idle {
        case .idle, .loading: .loading
        case .failed: .failed
        case .loaded(let list): list.first { $0.id == id }.map { .ready($0) } ?? .missing
        }
    }

    // MARK: Words

    var gameTitle: String { game.map(PlayerText.title(of:)) ?? ref.title ?? "" }
    var creator: String? { (game?.creator ?? ref.creator).flatMap { $0.isEmpty ? nil : $0 } }

    /// The picture that was shared, from the live game as soon as it is there.
    var art: String? {
        guard let game else { return ref.image }
        return game.images.indices.contains(ref.shot) ? game.images[ref.shot] : game.cover ?? ref.image
    }

    /// An open room has a name of its own.
    var title: String {
        guard let room, !room.name.isEmpty else { return gameTitle }
        return RoomWords.name(room)
    }

    var detail: String? {
        if let room { return RoomWords.standing(room, of: game) }
        return creator.map { OnvoFormat.leftToRight("@\($0)") }
    }

    /// How many said that they want to play, and whether the reader is one of them.
    var interest: (count: Int, isMine: Bool) {
        switch state.action {
        case .interest(let on, let count): (count, on)
        case .manage(let count, false): (count, false)
        default: (0, false)
        }
    }

    /// "Looking for players", then "3 interested". Only while there is no room yet. In a chat it is
    /// about the one person: "Waiting for Maya", then "Maya is in the room".
    var players: String? {
        if let wait { return tr(wait.state == .joined ? "invite.isHere" : "invite.waitingFor", ["name": wait.name]) }
        return state.label == .playInvite ? InviteText.interest(interest.count) : nil
    }

    /// With the seats, where nothing else says them.
    var status: (text: String, icon: OnvoIcon)? {
        guard let badge, state.label == .roomInvite, let room else { return badge }
        return (PlayerText.line(badge.text, Self.seats(room)), badge.icon)
    }

    /// What this is. A plain game says nothing.
    var badge: (text: String, icon: OnvoIcon)? {
        switch state.label {
        case .none: nil
        case .playInvite: (tr("invite.as.play"), .personPlus)
        case .roomInvite: (tr("invite.as.room"), .people)
        case .inviteEnded: (tr("invite.card.ended"), .clock)
        case .roomEnded: (tr("invite.card.roomEnded"), .clock)
        case .unavailable: (tr("invite.card.missing"), .alert)
        }
    }

    /// Something can still happen here, so its label may shine.
    var isOpen: Bool { state.label == .playInvite || state.label == .roomInvite }

    static func seats(_ room: Room) -> String { OnvoFormat.leftToRight("\(room.occupied)/\(room.capacity)") }
}
