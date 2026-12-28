import Foundation
import OnvoPlay

/// A room as strangers see it. It names no host and does not say if there is voice.
struct Room: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let capacity: Int
    /// Every held seat: players, spectators, people reconnecting and tickets not used yet.
    let occupied: Int
    /// Connected players only.
    let playing: Int
    let listed: Bool
    let requiresApproval: Bool
    let requiresCode: Bool
    let locked: Bool
    /// Older room servers leave it out, and there it means true.
    let allowGuests: Bool
    /// Nil when the host is anonymous or the country is unknown.
    let creatorCountry: String?
    /// ISO 3166-1 alpha-2. Empty lets everyone in.
    let allowedCountries: [String]

    private enum CodingKeys: String, CodingKey {
        case id, name, capacity, occupied, playing, listed, requiresApproval, requiresCode, locked
        case allowGuests, creatorCountry, allowedCountries
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name).trimmingCharacters(in: .whitespacesAndNewlines)
        capacity = try c.decode(Int.self, forKey: .capacity)
        occupied = try c.decode(Int.self, forKey: .occupied)
        playing = try c.decode(Int.self, forKey: .playing)
        listed = try c.decode(Bool.self, forKey: .listed)
        requiresApproval = try c.decode(Bool.self, forKey: .requiresApproval)
        requiresCode = try c.decode(Bool.self, forKey: .requiresCode)
        locked = try c.decode(Bool.self, forKey: .locked)
        allowGuests = c.read(.allowGuests, or: true)
        creatorCountry = c.readText(.creatorCountry)
        allowedCountries = c.readList(.allowedCountries)
    }

    /// The same room as the game engine reports it, which also knows private ones.
    init(_ listing: RoomListing) {
        id = listing.id
        name = listing.name.trimmingCharacters(in: .whitespacesAndNewlines)
        capacity = listing.capacity
        occupied = listing.occupied
        playing = listing.playing
        listed = listing.listed
        requiresApproval = listing.requiresApproval
        requiresCode = listing.requiresCode
        locked = listing.locked
        allowGuests = listing.allowGuests ?? true
        creatorCountry = listing.creatorCountry
        allowedCountries = listing.allowedCountries
    }

    var isFull: Bool { occupied >= capacity }
    var hasOpenSeat: Bool { !locked && !isFull }
    var freeSeats: Int { max(capacity - occupied, 0) }

    /// How hard it is to enter: at once, after an approval or a code, full, locked.
    var rank: Int {
        if locked { return 3 }
        if isFull { return 2 }
        return requiresApproval || requiresCode ? 1 : 0
    }
}

/// Somebody in a public room who lets others see it.
struct RoomFace: Decodable, Sendable, Hashable, Identifiable {
    let isHost: Bool
    let username: String
    let displayName: String?
    let avatarUrl: String?

    var id: String { username }
    var name: String { displayName ?? username }

    private enum CodingKeys: String, CodingKey { case host, username, displayName, avatarUrl }

    init(isHost: Bool = false, username: String, displayName: String? = nil, avatarUrl: String? = nil) {
        self.isHost = isHost
        self.username = username
        self.displayName = displayName
        self.avatarUrl = avatarUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        username = try c.decode(String.self, forKey: .username)
        isHost = c.read(.host, or: false)
        displayName = c.readText(.displayName)
        avatarUrl = c.readText(.avatarUrl)
    }
}

/// One public room in the directory of many games.
struct RoomEntry: Decodable, Sendable, Hashable, Identifiable {
    let game: String
    /// Drop the entry when the card of the game has another version.
    let version: Int
    let room: Room
    /// The host first. Not everybody: `room.occupied` is the true number. Nil from a server that does not
    /// send people, and then nothing can be said about the host either.
    let people: [RoomFace]?

    var id: String { room.id }

    private enum CodingKeys: String, CodingKey { case game, version, room, people }

    init(game: String, version: Int, room: Room, people: [RoomFace]? = nil) {
        self.game = game
        self.version = version
        self.room = room
        self.people = people
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        game = try c.decode(String.self, forKey: .game)
        version = try c.decode(Int.self, forKey: .version)
        room = try c.decode(Room.self, forKey: .room)
        people = c.contains(.people) ? c.readList(.people) : nil
    }

    /// Seats you can take now, then seats behind an approval or a code, then full, then
    /// locked. Busier rooms first. Equal rooms keep the server's order.
    static func arranged(_ entries: [RoomEntry]) -> [RoomEntry] {
        return entries.enumerated().sorted { a, b in
            let (x, y) = (a.element.room, b.element.room)
            if x.rank != y.rank { return x.rank < y.rank }
            if x.playing != y.playing { return x.playing > y.playing }
            return a.offset < b.offset
        }.map(\.element)
    }
}

/// The public room somebody is in, if their profile shows it.
struct ProfileRoom: Decodable, Sendable, Hashable {
    let game: String
    let hosting: Bool
    let room: Room
}

/// A new room. The host's seat is held for this login, and nobody can enter before the host.
struct PreparedRoom: Decodable, Sendable, Hashable {
    let roomId: String
    let claimSeconds: Int
}

/// What the main button of a room does for this viewer.
enum RoomGate: Equatable, Sendable {
    case gone, locked, full, signIn
    case join(asGuest: Bool, approval: Bool)

    /// `room` is nil when it left the list or its lookup answered `unavailable`.
    static func resolve(room: Room?, gameAllowsGuests: Bool, signedIn: Bool) -> RoomGate {
        guard let room else { return .gone }
        if room.locked { return .locked }
        if room.isFull { return .full }
        if !signedIn && !(gameAllowsGuests && room.allowGuests) { return .signIn }
        return .join(asGuest: !signedIn, approval: room.requiresApproval)
    }
}
