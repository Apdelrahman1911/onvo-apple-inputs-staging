/// What a game may know about its session. The keys, their order and the difference between
/// a missing value and `null` follow `view()` in packages/onvo/player/controllers/session.js.
enum GameView {
    struct Solo {
        var session: String
        var seat: String
        var isEntering: Bool
        /// Plays openly with an account. Someone who hid it is not told on.
        var isSignedIn = false
        var name: String
        var leaveReason: String?
        var save: RawJSON?
        var version: Int
    }

    static func json(_ solo: Solo) -> RawJSON {
        let seat = RawJSON(solo.seat)
        return .object([
            ("session", RawJSON(solo.session)),
            ("roomId", .null),
            ("connection", RawJSON(solo.isEntering ? "joining" : "solo")),
            ("leaveReason", solo.leaveReason.map { RawJSON($0) }),
            ("group", .null),
            ("groupScope", .null),
            ("voiceRange", .null),
            ("rulesOnly", RawJSON(false)),
            ("owners", .object([])),
            ("soloProfile", RawJSON(solo.isSignedIn)),
            ("names", .object([(solo.seat, RawJSON(solo.name))])),
            ("countries", .object([])),
            ("creatorCountry", .null),
            ("allowedCountries", .array([])),
            ("collections", .array([])),
            ("self", seat),
            ("host", seat),
            ("players", .array([seat])),
            ("seats", .array([seat])),
            ("data", solo.save ?? .null),
            ("version", RawJSON(solo.version)),
            ("online", RawJSON(false)),
            ("connected", RawJSON(!solo.isEntering)),
        ])
    }

    static func json(_ room: RoomSnapshot, session: String, names: SeatNames) -> RawJSON {
        let seats = room.seats
        func bySeat(_ value: (RoomMember) -> RawJSON) -> RawJSON { .object(room.members.map { ($0.id, value($0)) }) }
        func text(_ value: String?) -> RawJSON { value.map { RawJSON($0) } ?? .null }
        return .object([
            ("session", RawJSON(session)),
            ("roomId", RawJSON(room.id)),
            ("connection", RawJSON(room.status.rawValue)),
            ("hostReturnAt", room.hostReturnAt.map { RawJSON($0) }),
            ("group", room.audience.group.map { .object([("id", RawJSON($0.id)), ("label", RawJSON($0.label))]) } ?? .null),
            ("groupScope", text(room.audience.scope)),
            ("voiceRange", (room.voice ? room.channels.range : nil).map { RawJSON($0) } ?? .null),
            ("rulesOnly", RawJSON(room.audience.rulesOnly)),
            ("rates", room.rates.map(rates)),
            // Null means a room without an end. Without a policy nothing is known.
            ("roomExpiresAt", room.policy.map { $0.expiresAt.map { RawJSON($0) } ?? .null }),
            ("owners", bySeat { RawJSON($0.ownerId) }),
            ("identities", bySeat { RawJSON($0.anonymous == true ? "anonymous" : $0.guest ? "guest" : "public") }),
            ("names", bySeat { RawJSON(names.name(of: $0, isSelf: $0.id == room.selfID)) }),
            ("countries", bySeat { text($0.country) }),
            ("genders", .object(room.members.map { ($0.id, $0.sharedGender.map { RawJSON($0) }) })),
            ("creatorCountry", text(room.listing.creatorCountry)),
            ("allowedCountries", .array(room.listing.allowedCountries.map { RawJSON($0) })),
            ("collections", .array(room.collections.map {
                .object([("name", RawJSON($0.name)), ("write", RawJSON($0.write.rawValue))])
            })),
            ("self", RawJSON(room.selfID)),
            ("host", RawJSON(room.hostID)),
            ("players", .array(seats.filter(\.connected).map { RawJSON($0.id) })),
            ("seats", .array(seats.map { RawJSON($0.id) })),
            ("data", room.state),
            ("version", RawJSON(room.version)),
            ("online", RawJSON(true)),
            ("connected", RawJSON(room.status == .connected)),
        ])
    }

    /// Whether the game hears about a change. Requests, moderation, mutes and readiness are the
    /// player's business and would only make games redraw. Follows `change` in player/index.js.
    static func isNews(_ new: RoomSnapshot, after old: RoomSnapshot) -> Bool {
        new.version != old.version
            || new.status != old.status
            || new.hostID != old.hostID
            || new.hostReturnAt != old.hostReturnAt
            || new.listing.allowedCountries != old.listing.allowedCountries
            || new.listing.creatorCountry != old.listing.creatorCountry
            || new.audience.scope != old.audience.scope
            || new.audience.group?.label != old.audience.group?.label
            || new.audience.rulesOnly != old.audience.rulesOnly
            || new.channels.range != old.channels.range
            || !new.members.elementsEqual(old.members) {
                $0.id == $1.id && $0.connected == $1.connected && $0.spectator == $1.spectator && $0.country == $1.country
                    && $0.sharedGender == $1.sharedGender
            }
    }

    private static func rates(_ rates: RoomRates) -> RawJSON {
        .object([
            ("playerHz", RawJSON(rates.playerHz)),
            ("roomHz", RawJSON(rates.roomHz)),
            ("playerEvents", RawJSON(rates.playerEvents)),
            ("roomEvents", RawJSON(rates.roomEvents)),
        ])
    }
}
