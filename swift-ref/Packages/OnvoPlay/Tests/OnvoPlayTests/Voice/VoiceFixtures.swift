@testable import OnvoPlay

extension RoomSnapshot {
    /// A voice room with two seats, seen by `me`.
    static func voice(id: String = "room", revision: Int = 1, isOn: Bool = true, channel: RoomVoiceChannel? = .room, scope: String? = nil,
                      canSpeak: Bool = true, range: Double? = nil, status: Status = .connected, selfID: String = "me",
                      generation: Int = 0, media: String? = "media") -> RoomSnapshot {
        var room = RoomSnapshot(
            listing: RoomListing(id: id, name: "Room", capacity: 4, occupied: 2, playing: 2),
            voiceAvailable: true, voice: isOn, voiceRevision: revision, channels: RoomChannels(range: range),
            audience: RoomAudience(scope: scope, voice: channel, canSpeak: canSpeak),
            hostID: "ana", members: [RoomMember(id: selfID), RoomMember(id: "ana")], selfID: selfID, status: status
        )
        room.generation = generation
        room.voiceInstance = media
        return room
    }
}

extension RoomVoiceAccess {
    static func grant(revision: Int = 1, publish: Bool = true, bitrate: Int? = 64_000) -> RoomVoiceAccess {
        RoomVoiceAccess(url: "wss://voice.test", token: "token", revision: revision, publish: publish, audioBitrate: bitrate)
    }
}
