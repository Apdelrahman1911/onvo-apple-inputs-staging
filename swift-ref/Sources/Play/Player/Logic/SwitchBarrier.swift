import OnvoPlay

/// Why a game can not be the next one of a room. The service has the last word, but nobody should
/// find out only after a tap.
enum SwitchBarrier: String {
    /// More people are here than can play it.
    case tooSmall
    /// It needs more people than this room may ever have.
    case needsMore
    /// Guests are here, and the game is only for accounts.
    case members

    init?(_ game: Game, in room: RoomSnapshot) {
        if game.capacity < room.listing.occupied {
            self = .tooSmall
        } else if game.minPlayers > room.switchCapacity ?? room.listing.capacity {
            self = .needsMore
        } else if !game.guests, room.members.contains(where: \.guest) {
            self = .members
        } else {
            return nil
        }
    }
}
