import OnvoPlay

/// What this player may do about one seat. The room checks again; this only decides what is offered.
struct SeatActions: Equatable {
    var profile = false
    var message = false
    var silence = false
    var hideMessages = false
    /// Groups the seat can be moved to. Empty when that is not up to this player.
    var groups: [RoomGroup] = []
    var mute = false
    var muteText = false
    var muteVoice = false
    var moderator = false
    var permissions = false
    var kick = false
    var ban = false
    var makeHost = false

    /// Whether a menu has anything to show.
    var isEmpty: Bool { self == SeatActions() }

    init() {}

    /// - Parameter isBlocked: this player blocked the account. The room already hides its words and voice.
    init(seat: RoomMember, in room: RoomSnapshot, hasProfile: Bool, isBlocked: Bool = false) {
        let isMe = seat.id == room.selfID
        let targetIsHost = seat.id == room.hostID
        let isManager = room.isHost || room.me?.moderator == true
        // Moderators can not act on the host or on each other.
        let canAct = isManager && !isMe && !targetIsHost && (room.isHost || !seat.moderator)

        profile = hasProfile
        message = !isMe && !isBlocked && room.audience.direct && seat.connected && !seat.spectator
        silence = !isMe && !isBlocked && room.isAudible
        hideMessages = !isMe && !isBlocked && room.chat
        if room.can(.assign), !room.audience.managed, canAct || (isMe && room.isHost) {
            groups = room.channels.groups
        }
        if canAct, room.can(.mute) {
            mute = true
            muteText = true
            muteVoice = room.voiceAvailable
        }
        if room.isHost, !isMe {
            moderator = seat.connected && !seat.spectator
            permissions = seat.moderator
            makeHost = seat.connected && !seat.guest && !seat.spectator
        }
        kick = canAct && room.can(.kick)
        ban = canAct && room.can(.ban)
    }
}

/// Something about a person that asks first.
struct SeatConfirmation: Equatable {
    enum Kind { case makeHost, kick, ban }
    let kind: Kind
    let seat: String
    let name: String

    /// The person can leave and the host can change while the question is on the screen.
    func isAllowed(in room: RoomSnapshot?) -> Bool {
        guard let room, let member = room.member(seat) else { return false }
        let actions = SeatActions(seat: member, in: room, hasProfile: false)
        switch kind {
        case .makeHost: return actions.makeHost
        case .kick: return actions.kick
        case .ban: return actions.ban
        }
    }
}

/// The one word that describes a seat, first match wins.
enum SeatStanding: Equatable {
    case reconnecting, host, moderator, spectator, player

    init(_ seat: RoomMember, hostID: String) {
        if !seat.connected { self = .reconnecting }
        else if seat.id == hostID { self = .host }
        else if seat.moderator { self = .moderator }
        else if seat.spectator { self = .spectator }
        else { self = .player }
    }
}

/// How the voice of a seat is doing right now, for the row of a person.
enum SeatVoice: Equatable {
    case silenced, speaking, micOn, listening

    /// Nil while there is no voice connection to tell anything about.
    init?(seat: String, isConnected: Bool, silenced: Set<String>, speaking: Set<String>, openMics: Set<String>) {
        guard isConnected else { return nil }
        if silenced.contains(seat) { self = .silenced }
        else if speaking.contains(seat) { self = .speaking }
        else if openMics.contains(seat) { self = .micOn }
        else { self = .listening }
    }
}
