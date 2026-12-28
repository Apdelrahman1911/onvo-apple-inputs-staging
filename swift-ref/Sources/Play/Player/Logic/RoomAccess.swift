import Foundation
import OnvoPlay

/// A reason why a room is harder to enter than a tap.
enum RoomLimit: Hashable {
    case countries([String])
    case locked, full, code, approval

    static func all(of room: RoomListing) -> [RoomLimit] {
        var limits: [RoomLimit] = []
        if !room.allowedCountries.isEmpty { limits.append(.countries(room.allowedCountries)) }
        if room.locked { limits.append(.locked) }
        // The seat of the owner is held, so a full room is not full for them.
        if room.isFull, !room.holdsOwnSeat { limits.append(.full) }
        if room.requiresCode { limits.append(.code) }
        if room.requiresApproval { limits.append(.approval) }
        return limits
    }
}

extension RoomListing {
    /// The login that asks still has a seat there: as the host, or from before the room changed its game.
    var holdsOwnSeat: Bool { claimOwner == true || resumeGame == true }
    var isFull: Bool { occupied >= capacity }
    /// Whether the row in the list leads anywhere.
    var hasOpenSeat: Bool { !locked && !isFull }
}

/// How many people play in public rooms right now.
struct RoomActivity: Equatable {
    /// The service lists no more rooms than this, so a full list is not everything.
    private static let longestList = 100

    let playing: Int
    let rooms: Int

    /// - Parameters:
    ///   - list: the public rooms, once they are loaded. Newer than the numbers of the card.
    ///   - playing: from the card of the game, like `rooms`.
    init?(list: [RoomListing]?, playing: Int?, rooms: Int?) {
        if let list, list.count < Self.longestList {
            self.playing = list.reduce(0) { $0 + $1.playing }
            self.rooms = list.count
        } else if let playing, let rooms {
            self.playing = playing
            self.rooms = rooms
        } else {
            return nil
        }
    }
}

/// What the main button of an invitation does.
enum InviteGate: Equatable {
    case checking
    case returnToRoom, startHosting
    case signIn
    case hostAway(until: Date)
    case locked, full
    case request, join

    /// - Parameter room: nil until the room has answered.
    init(room: RoomListing?, hasAccount: Bool, now: Date) {
        guard let room else {
            self = .checking
            return
        }
        let hostReturn = room.hostReturnAt.map { Date(timeIntervalSince1970: $0 / 1000) }
        if room.holdsOwnSeat {
            self = hostReturn == nil && room.resumeGame != true ? .startHosting : .returnToRoom
        } else if room.allowGuests == false, !hasAccount {
            self = .signIn
        } else if let hostReturn, hostReturn > now {
            self = .hostAway(until: hostReturn)
        } else if room.locked {
            self = .locked
        } else if room.isFull {
            self = .full
        } else {
            self = room.requiresApproval ? .request : .join
        }
    }

    var isEnabled: Bool {
        switch self {
        case .returnToRoom, .startHosting, .signIn, .request, .join: true
        case .checking, .hostAway, .locked, .full: false
        }
    }

    /// The owner takes the seat back without a code or a choice of identity.
    var isOwner: Bool { self == .returnToRoom || self == .startHosting }
}

/// Room codes: 4 to 32 plain letters, digits, underscores and dashes. Case matters.
enum RoomCode {
    static let maxLength = 32

    static func isValid(_ code: String) -> Bool {
        (4...maxLength).contains(code.utf8.count) && code.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 95 || $0 == 45
        }
    }
}
