import Foundation
import OnvoPlay

/// What the main button of a room does for this person. The first match wins.
enum RoomAction: Equatable {
    /// This app already sits in the room.
    case back
    /// The own seat waits for its host for a moment.
    case returnToSeat
    case startHosting
    case gone
    case hostAway(until: Date)
    case locked, full, signIn, request
    case join(asGuest: Bool)

    /// For lists, cards and profiles, which only know the public side of a room.
    init(_ room: Room, game: Game, isMember: Bool, isInside: Bool) {
        self.init(room, claimsSeat: false, resumesSeat: false, hostReturn: nil, gameAllowsGuests: game.allowsGuests,
                  isMember: isMember, isInside: isInside, now: .now)
    }

    /// - Parameters:
    ///   - room: nil once the room service said that it is not available.
    ///   - claimsSeat: this login opened the room, and its seat is free for it.
    ///   - resumesSeat: this login was in the room before its game changed, and the seat waits for a moment.
    ///   - hostReturn: until when the room waits for a host who dropped out.
    init(_ room: Room?, claimsSeat: Bool, resumesSeat: Bool = false, hostReturn: Date?, gameAllowsGuests: Bool,
         isMember: Bool, isInside: Bool, now: Date) {
        if isInside {
            self = .back
        } else if let room {
            if claimsSeat || resumesSeat {
                self = hostReturn == nil && !resumesSeat ? .startHosting : .returnToSeat
            } else if let hostReturn, hostReturn > now {
                self = .hostAway(until: hostReturn)
            } else {
                switch RoomGate.resolve(room: room, gameAllowsGuests: gameAllowsGuests, signedIn: isMember) {
                case .gone: self = .gone
                case .locked: self = .locked
                case .full: self = .full
                case .signIn: self = .signIn
                case .join(_, approval: true): self = .request
                case .join(let asGuest, approval: false): self = .join(asGuest: asGuest)
                }
            }
        } else {
            self = .gone
        }
    }

    var isEnabled: Bool {
        switch self {
        case .gone, .hostAway, .locked, .full: false
        case .back, .returnToSeat, .startHosting, .signIn, .request, .join: true
        }
    }

    /// Leads into the room, so it needs a connection.
    var enters: Bool {
        switch self {
        case .returnToSeat, .startHosting, .request, .join: true
        default: false
        }
    }

    /// The host takes the seat back without a code or a choice of identity.
    var isOwnSeat: Bool { self == .returnToSeat || self == .startHosting }

    /// Whether a name can be typed. The seat of a host who was already there keeps its own.
    /// - Parameters:
    ///   - isHidden: a guest, or a member who enters without the profile.
    ///   - reservesHiddenSeat: the room holds the seat of its host without a profile.
    func asksForNickname(isHidden: Bool, reservesHiddenSeat: Bool) -> Bool {
        switch self {
        case .request, .join, .locked, .full, .hostAway: isHidden
        case .startHosting: reservesHiddenSeat
        case .back, .returnToSeat, .signIn, .gone: false
        }
    }

    func titleKey(isShort: Bool = false) -> String {
        switch self {
        case .back, .returnToSeat: "rooms.back"
        case .startHosting: "rooms.startHosting"
        case .gone: "rooms.state.gone"
        case .hostAway: "player.host.away"
        case .locked: "rooms.state.locked"
        case .full: "rooms.state.full"
        case .signIn: isShort ? "rooms.signIn" : "rooms.joinSignIn"
        case .request: isShort ? "rooms.request.short" : "rooms.request"
        case .join(let asGuest): asGuest && !isShort ? "rooms.joinGuest" : "rooms.join"
        }
    }
}

/// The one mark on a cover that says why a room is harder to enter.
enum RoomMark: CaseIterable {
    case locked, full, approval, code

    init?(_ room: Room) {
        if room.locked { self = .locked }
        else if room.isFull { self = .full }
        else if room.requiresApproval { self = .approval }
        else if room.requiresCode { self = .code }
        else { return nil }
    }

    var titleKey: String {
        switch self {
        case .locked: "rooms.state.locked"
        case .full: "rooms.state.full"
        case .approval: "rooms.state.approval"
        case .code: "rooms.state.code"
        }
    }
}

/// Why the facts of a room could not be read. Only the room service itself can say that a
/// room is gone: a lost connection is not a closed room.
enum RoomProblem: Equatable {
    case gone, offline, unreachable, needsAccount, tooOften

    init(_ error: any Error) {
        guard let error = error as? APIError else {
            self = .unreachable
            return
        }
        switch (error.rawCode, error.httpStatus) {
        case ("unavailable", _), (_, 404), (_, 410): self = .gone
        case ("account_required", _): self = .needsAccount
        case (_, 429): self = .tooOften
        case ("network_error", _): self = .offline
        default: self = .unreachable
        }
    }
}
