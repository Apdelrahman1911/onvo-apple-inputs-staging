import Foundation

/// What a shared game card says and offers. One pure rule for posts, stories, chats and
/// the composer, so the same invitation never disagrees with itself in two places.
struct GameCardState: Equatable, Sendable {
    enum Label: Equatable, Sendable { case none, playInvite, roomInvite, inviteEnded, roomEnded, unavailable }
    enum Action: Equatable, Sendable {
        case none, loading, retry
        case play, view, signIn
        case join(room: String, guest: Bool, approval: Bool)
        /// Opens the room preview, which can ask about a private room.
        case viewRoom
        /// This device already sits in the room.
        case back
        case locked, full
        case interest(on: Bool, count: Int)
        case manage(count: Int, hasRoom: Bool)
    }

    /// Where the card is. Only the root of a post and a story can hold an invitation.
    enum Place: Equatable, Sendable {
        case post(createdAt: Date)
        case story
        /// A reply or a quoted post.
        case reply
        /// A direct or group message.
        case message
        /// The preview inside a composer.
        case draft
    }

    enum Lookup<Value: Equatable & Sendable>: Equatable, Sendable { case loading, failed, missing, ready(Value) }

    /// The facts of the live game a card needs.
    struct Release: Equatable, Sendable { let version: Int; let guests: Bool }

    var label: Label
    var action: Action

    /// `invite` is read for `.post` and `.story` when signed in. `room` is the entry of the
    /// game's public list with the card's room id: `.missing` once the list no longer has it.
    /// `pasted` marks a link found in plain text: it names no release, it holds no invitation,
    /// and a room the public list does not have may simply be private.
    static func resolve(
        _ ref: GameRef, place: Place, signedIn: Bool, pasted: Bool = false, game: Lookup<Release>,
        invite: Lookup<RoomInvite> = .missing, room: Lookup<Room> = .missing,
        currentRoom: String? = nil, now: Date = .now
    ) -> GameCardState {
        let invited: Label = switch ref.kind { case .game: .none; case .invite: .playInvite; case .room: .roomInvite }

        let release: Release
        switch game {
        case .loading: return .init(label: invited, action: .loading)
        case .failed: return .init(label: .unavailable, action: .retry)
        case .missing: return .init(label: .unavailable, action: .none)
        case .ready(let value): release = value
        }
        let play: Action = signedIn || release.guests ? .play : .signIn
        if ref.kind == .game { return .init(label: .none, action: place == .draft ? .none : play) }

        // An invitation belongs to one exact release and, in a post, to one day.
        if !pasted {
            if release.version != ref.version { return .init(label: .inviteEnded, action: .view) }
            if case .post(let createdAt) = place, now >= createdAt.addingTimeInterval(RoomInvite.lifetime) {
                return .init(label: .inviteEnded, action: .view)
            }
        }
        if place == .draft { return .init(label: invited, action: .none) }

        let hasInvite = switch place { case .post, .story: signedIn && !pasted; default: false }
        guard hasInvite else {
            if ref.kind == .invite { return .init(label: invited, action: place == .message ? play : .view) }
            if pasted, room == .missing, ref.room != currentRoom { return .init(label: .roomInvite, action: .viewRoom) }
            return seat(room, id: ref.room, release: release, signedIn: signedIn, currentRoom: currentRoom)
        }
        switch invite {
        case .loading: return .init(label: invited, action: .loading)
        case .failed: return .init(label: invited, action: .retry)
        // Revoked, expired, removed or hidden from this viewer. The server does not say which.
        case .missing: return .init(label: .inviteEnded, action: .view)
        case .ready(let state):
            let opened = state.roomId != nil || ref.kind == .room || !state.available
            if state.owner {
                let ended = opened && state.roomId == nil && ref.room != nil && room == .missing
                let label: Label = ended ? .roomEnded : opened ? .roomInvite : invited
                return .init(label: label, action: .manage(count: state.count, hasRoom: opened))
            }
            if let id = state.roomId {
                if id == currentRoom { return .init(label: .roomInvite, action: .back) }
                let approval = if case .ready(let live) = room, live.id == id { live.requiresApproval } else { false }
                return .init(label: .roomInvite, action: .join(room: id, guest: false, approval: approval))
            }
            if state.available { return .init(label: .playInvite, action: .interest(on: state.interested, count: state.count)) }
            // Not available: locked, full or gone. The room list tells which, when the card has the id.
            guard ref.room != nil else { return .init(label: .roomInvite, action: .view) }
            // The list is read more often, so a seat that opened again wins over the older answer.
            let detail = seat(room, id: ref.room, release: release, signedIn: true, currentRoom: currentRoom)
            return detail.action == .retry ? .init(label: .roomInvite, action: .view) : detail
        }
    }

    private static func seat(
        _ room: Lookup<Room>, id: String?, release: Release, signedIn: Bool, currentRoom: String?
    ) -> GameCardState {
        if let id, id == currentRoom { return .init(label: .roomInvite, action: .back) }
        switch room {
        case .loading: return .init(label: .roomInvite, action: .loading)
        case .failed: return .init(label: .roomInvite, action: .retry)
        case .missing: return .init(label: .roomEnded, action: .view)
        case .ready(let live):
            let action: Action = switch RoomGate.resolve(room: live, gameAllowsGuests: release.guests, signedIn: signedIn) {
            case .gone: .view
            case .locked: .locked
            case .full: .full
            case .signIn: .signIn
            case .join(let guest, let approval): .join(room: live.id, guest: guest, approval: approval)
            }
            return .init(label: .roomInvite, action: action)
        }
    }
}
