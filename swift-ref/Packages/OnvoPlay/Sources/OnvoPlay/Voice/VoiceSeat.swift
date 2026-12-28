/// What voice needs to know about a seat. Nil when the room has no voice for it.
struct VoiceSeat: Sendable, Equatable {
    enum Channel: Sendable, Equatable {
        case room
        case group(scope: String?)
    }

    /// New in every room, so it also tells two rooms apart.
    let id: String
    let room: String
    /// Counts the games of the room.
    let generation: Int
    /// The media room, where the service names it.
    let instance: String?
    let revision: Int
    let channel: Channel
    /// The room socket is up. Voice needs it: only the room can take rights away in time.
    let isConnected: Bool
    let maySpeak: Bool

    init?(_ snapshot: RoomSnapshot?) {
        guard let snapshot, snapshot.isAudible, snapshot.status != .closed else { return nil }
        id = snapshot.selfID
        room = snapshot.id
        generation = snapshot.generation
        instance = snapshot.voiceInstance
        revision = snapshot.voiceRevision
        channel = snapshot.audience.voice == .group ? .group(scope: snapshot.audience.scope) : .room
        isConnected = snapshot.status == .connected
        maySpeak = isConnected && snapshot.me != nil && snapshot.audience.canSpeak
    }

    func isSame(as other: VoiceSeat) -> Bool { id == other.id && room == other.room }

    /// The same call still serves this seat.
    func hasSameMedia(as other: VoiceSeat) -> Bool {
        isSame(as: other) && generation == other.generation && instance == other.instance && revision == other.revision
    }

    /// The next game of the room, with nothing else changed about who hears whom.
    func continues(_ other: VoiceSeat) -> Bool {
        isSame(as: other) && generation == other.generation + 1 && instance != nil && instance == other.instance
            && revision == other.revision && channel == other.channel && maySpeak == other.maySpeak
    }
}
