// The room as the service writes it. Fields that older servers leave out get their
// defaults, and words this version does not know are skipped instead of losing the room.

extension RoomSnapshot {
    init?(wire: RawJSON, selfID: String) {
        guard let room = try? JSONSlices(wire), let hostID = room.string("hostId"),
              let members = room.value("members")?.array?.compactMap(RoomMember.init(wire:)),
              let listing = RoomListing(wire: room) else { return nil }
        self.init(
            listing: listing,
            policy: room.value("policy").flatMap(RoomPolicy.init(wire:)),
            rates: room.value("rates").flatMap(RoomRates.init(wire:)),
            collections: room.value("collections")?.array?.compactMap(RoomCollection.init(wire:)) ?? [],
            requests: room.value("requests")?.array?.compactMap(RoomJoinRequest.init(wire:)) ?? [],
            chat: room.value("chat")?.bool ?? true,
            takesReactions: room.value("reactions")?.bool ?? false,
            voiceAvailable: room.value("voiceAvailable")?.bool ?? false,
            voice: room.value("voice")?.bool ?? false,
            voiceRevision: room.value("voiceRevision")?.int ?? 0,
            channels: room.value("channels").map(RoomChannels.init(wire:)) ?? RoomChannels(),
            audience: room.value("audience").map(RoomAudience.init(wire:)) ?? RoomAudience(),
            banned: room.value("banned")?.array?.compactMap(\.string) ?? [],
            hostID: hostID,
            hostReturnAt: room.value("hostReturnAt")?.double,
            members: members,
            state: room["state"] ?? .null,
            version: room.value("version")?.int ?? 0,
            selfID: selfID
        )
        generation = room.value("generation")?.int ?? 0
        switchCapacity = room.value("switchCapacity")?.int
        hasCreatorHost = room.value("creatorHost")?.bool
        voiceInstance = room.string("voiceInstance")
    }
}

extension RoomListing {
    fileprivate init?(wire room: JSONSlices) {
        guard let id = room.string("id") else { return nil }
        let occupied = room.value("occupied")?.int ?? 0
        self.init(
            id: id,
            name: room.string("name") ?? "",
            capacity: room.value("capacity")?.int ?? 0,
            occupied: occupied,
            playing: room.value("playing")?.int ?? occupied,
            listed: room.value("listed")?.bool ?? false,
            requiresApproval: room.value("requiresApproval")?.bool ?? false,
            requiresCode: room.value("requiresCode")?.bool ?? false,
            locked: room.value("locked")?.bool ?? false,
            allowGuests: room.value("allowGuests")?.bool,
            creatorCountry: room.string("creatorCountry"),
            allowedCountries: room.value("allowedCountries")?.array?.compactMap(\.string) ?? [],
            hostReturnAt: room.value("hostReturnAt")?.double
        )
    }
}

extension RoomMember {
    fileprivate init?(wire: JSONValue) {
        guard let id = wire["id"]?.string else { return nil }
        self.init(
            id: id,
            country: wire["country"]?.string,
            gender: wire["gender"]?.string,
            guest: wire["guest"]?.bool ?? false,
            anonymous: wire["anonymous"]?.bool,
            guestName: wire["guestName"]?.string,
            ownerId: wire["ownerId"]?.string ?? "",
            spectator: wire["spectator"]?.bool ?? false,
            role: wire["role"]?.string,
            connected: wire["connected"]?.bool ?? false,
            ready: wire["ready"]?.bool ?? false,
            muted: wire["muted"]?.bool ?? false,
            moderator: wire["moderator"]?.bool ?? false,
            textMuted: wire["textMuted"]?.bool ?? false,
            voiceMuted: wire["voiceMuted"]?.bool ?? false,
            group: wire["group"]?.string,
            permissions: [RoomPermission](wire: wire["permissions"])
        )
    }
}

extension RoomJoinRequest {
    init?(wire: JSONValue) {
        guard let id = wire["id"]?.string, let member = wire["member"]?.string,
              let expiresAt = wire["expiresAt"]?.double else { return nil }
        self.init(id: id, member: member, country: wire["country"]?.string, guest: wire["guest"]?.bool ?? false,
                  anonymous: wire["anonymous"]?.bool, guestName: wire["guestName"]?.string, spectator: wire["spectator"]?.bool ?? false, expiresAt: expiresAt)
    }
}

extension [RoomPermission] {
    fileprivate init(wire: JSONValue?) {
        self = wire?.array?.compactMap { $0.string.flatMap(RoomPermission.init(rawValue:)) } ?? []
    }
}

extension RoomGroup {
    fileprivate init?(wire: JSONValue) {
        guard let id = wire["id"]?.string else { return nil }
        self.init(id: id, label: wire["label"]?.string ?? id)
    }
}

extension RoomChannels {
    fileprivate init(wire: JSONValue) {
        self.init(
            groups: wire["groups"]?.array?.compactMap(RoomGroup.init(wire:)) ?? [],
            chat: wire["chat"]?.string.flatMap(Chat.init(rawValue:)) ?? .room,
            voice: wire["voice"]?.string.flatMap(Voice.init(rawValue:)) ?? .room,
            direct: wire["direct"]?.bool ?? false,
            range: wire["range"]?.double
        )
    }
}

extension RoomAudience {
    fileprivate init(wire: JSONValue) {
        self.init(
            managed: wire["managed"]?.bool ?? false,
            group: wire["group"].flatMap(RoomGroup.init(wire:)),
            scope: wire["scope"]?.string,
            roomChat: wire["roomChat"]?.bool ?? true,
            groupChat: wire["groupChat"]?.bool ?? false,
            direct: wire["direct"]?.bool ?? true,
            canChat: wire["canChat"]?.bool ?? true,
            voice: wire["voice"]?.string.flatMap(RoomVoiceChannel.init(rawValue:)),
            canSpeak: wire["canSpeak"]?.bool ?? false,
            permissions: [RoomPermission](wire: wire["permissions"]),
            rulesOnly: wire["rulesOnly"]?.bool ?? false
        )
    }
}

extension RoomRates {
    fileprivate init?(wire: JSONValue) {
        guard let playerHz = wire["playerHz"]?.double, let roomHz = wire["roomHz"]?.double else { return nil }
        self.init(playerHz: playerHz, roomHz: roomHz, playerEvents: wire["playerEvents"]?.double ?? 0,
                  roomEvents: wire["roomEvents"]?.double ?? 0)
    }
}

extension RoomPolicy {
    fileprivate init?(wire: JSONValue) {
        guard let tier = wire["tier"]?.string else { return nil }
        self.init(voiceIncluded: wire["voiceIncluded"]?.bool ?? false, tier: tier, expiresAt: wire["expiresAt"]?.double,
                  audioBitrate: wire["audioBitrate"]?.int ?? 40_000, warningSeconds: wire["warningSeconds"]?.double ?? 300)
    }
}

extension RoomCollection {
    fileprivate init?(wire: JSONValue) {
        guard let name = wire["name"]?.string, let write = wire["write"]?.string.flatMap(Writers.init(rawValue:))
        else { return nil }
        self.init(name: name, write: write)
    }
}
