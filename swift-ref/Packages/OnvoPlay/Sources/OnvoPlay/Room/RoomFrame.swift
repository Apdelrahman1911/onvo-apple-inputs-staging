/// A text frame from the room.
enum RoomFrame {
    /// The host has to admit this player. `waitMs` is relative, so a wrong clock cannot shorten it.
    case waiting(room: String?, expiresAt: Double, waitMs: Int?)
    case welcome(room: RawJSON, selfID: String)
    case room(RawJSON)
    case requests([RoomJoinRequest])
    case ack(id: String, error: String?, access: RawJSON?)
    /// Something for the game or the app, passed on as it is.
    case events([RoomEvent])
    /// The room goes on with another game. Which one it is only the answer to the handoff says.
    case gameChanged(generation: Int?, keepsVoice: Bool)
    /// A type from a newer server.
    case unknown

    /// Throws when the text is not a JSON object.
    init(_ text: String) throws {
        let frame = try JSONSlices(text)
        self = Self.read(frame) ?? .unknown
    }

    private static func read(_ frame: JSONSlices) -> RoomFrame? {
        switch frame.string("type") {
        case "waiting":
            return .waiting(room: frame.string("roomId"), expiresAt: frame.value("expiresAt")?.double ?? 0,
                            waitMs: frame.value("waitMs")?.int)
        case "welcome":
            guard let room = frame["room"], let selfID = frame.string("selfId") else { return nil }
            return .welcome(room: room, selfID: selfID)
        case "room":
            return frame["room"].map(RoomFrame.room)
        case "requests":
            return .requests(frame.value("requests")?.array?.compactMap(RoomJoinRequest.init(wire:)) ?? [])
        case "ack":
            guard let id = frame.string("id") else { return nil }
            return .ack(id: id, error: frame.string("error"), access: frame["access"])
        case "signals":
            guard let items = try? frame["items"]?.elements() else { return nil }
            return .events(items.compactMap { (try? JSONSlices($0)).flatMap(signal) })
        case "signal": return signal(frame).map { .events([$0]) }
        case "event": return event(frame).map { .events([$0]) }
        case "chat": return chat(frame).map { .events([.chat($0)]) }
        case "reaction": return reaction(frame).map { .events([.reaction($0)]) }
        case "data":
            guard let collection = frame.string("collection"), let key = frame.string("key") else { return nil }
            return .events([.data(RoomDataChange(collection: collection, key: key, revision: frame.string("revision")))])
        case "game_changed":
            return .gameChanged(generation: frame.value("generation")?.int, keepsVoice: frame.value("keepVoice")?.bool ?? false)
        case "release":
            guard let version = frame.value("version")?.int else { return nil }
            return .events([.release(ReleaseNotice(version: version, reloadAt: frame.value("reloadAt")?.double))])
        default:
            return nil
        }
    }

    private static func signal(_ frame: JSONSlices) -> RoomEvent? {
        guard let from = frame.string("from"), let name = frame.string("name") else { return nil }
        return .signal(from: from, name: name, data: frame["data"] ?? .null)
    }

    private static func event(_ frame: JSONSlices) -> RoomEvent? {
        guard let from = frame.string("from"), let name = frame.string("name") else { return nil }
        return .event(from: from, name: name, data: frame["data"] ?? .null, isPrivate: frame.value("private")?.bool ?? false)
    }

    private static func chat(_ frame: JSONSlices) -> RoomChatMessage? {
        guard let id = frame.string("id"), let from = frame.string("from"), let text = frame.string("text"),
              let target = readers(frame) else { return nil }
        return RoomChatMessage(id: id, from: from, text: text, target: target, reply: frame.string("reply"))
    }

    private static func reaction(_ frame: JSONSlices) -> RoomChatReaction? {
        guard let message = frame.string("message"), let from = frame.string("from"), let target = readers(frame) else { return nil }
        return RoomChatReaction(message: message, from: from, emoji: frame.string("emoji"), target: target)
    }

    private static func readers(_ frame: JSONSlices) -> RoomChatTarget? {
        switch frame.string("channel") {
        case "group": .group
        case "direct": frame.string("to").map(RoomChatTarget.direct)
        default: .room
        }
    }
}
