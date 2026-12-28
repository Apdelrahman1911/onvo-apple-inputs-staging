import Foundation

extension RoomConnection {
    func perform(_ command: RoomCommand) async throws {
        let (type, fields) = try Self.message(for: command)
        try await self.command(type, fields)
    }

    private static func message(for command: RoomCommand) throws -> (String, [(String, RawJSON?)]) {
        func about(_ member: String) -> (String, RawJSON?) { ("member", RawJSON(member)) }
        func value(_ isOn: Bool) -> (String, RawJSON?) { ("value", RawJSON(isOn)) }
        return switch command {
        case .ready(let isOn): ("ready", [value(isOn)])
        case .lock(let isOn): ("lock", [value(isOn)])
        case .listed(let isOn): ("listed", [value(isOn)])
        case .approval(let isOn): ("approval", [value(isOn)])
        case .countries(let codes): ("countries", [("countries", .array(codes.map { RawJSON($0) }))])
        case .decide(let request, let approve): ("decide", [("request", RawJSON(request)), value(approve)])
        case .role(let member, let role): ("role", [about(member), ("role", role.map { RawJSON($0) } ?? .null)])
        case .mute(let member, let isOn, let medium):
            ("mute", [about(member), value(isOn), ("medium", medium.map { RawJSON($0.rawValue) })])
        case .moderator(let member, let isOn, let permissions):
            ("moderator", [about(member), value(isOn), ("permissions", permissions.map { .array($0.map { RawJSON($0.rawValue) }) })])
        case .kick(let member): ("kick", [about(member)])
        case .ban(let member): ("ban", [about(member)])
        case .unban(let member): ("unban", [about(member)])
        case .transfer(let member): ("transfer", [about(member)])
        case .chatEnabled(let isOn): ("chatPolicy", [value(isOn)])
        case .voiceEnabled(let isOn): ("voicePolicy", [value(isOn)])
        case .channels(let channels): ("channels", [("channels", try RawJSON(encoding: channels))])
        case .assign(let member, let group): ("assign", [about(member), ("group", group.map { RawJSON($0) } ?? .null)])
        case .selectVoice(let channel): ("selectVoice", [("channel", RawJSON(channel.rawValue))])
        case .end: ("end", [])
        }
    }

    func chat(_ text: String, to target: RoomChatTarget, reply: String?) async throws {
        guard text.unicodeScalars.contains(where: { !$0.properties.isWhitespace && $0 != "\u{FEFF}" }), text.utf16.count <= 500 else {
            throw PlayError("invalid_chat")
        }
        try await command("chat", [("text", RawJSON(text))] + address(of: target) + [("reply", reply.map { RawJSON($0) })])
    }

    func react(_ emoji: String?, to message: String, in target: RoomChatTarget) async throws {
        try await command("react", [("message", RawJSON(message)), ("emoji", emoji.map { RawJSON($0) } ?? .null)] + address(of: target))
    }

    private func address(of target: RoomChatTarget) -> [(String, RawJSON?)] {
        switch target {
        case .room: [("channel", RawJSON("room"))]
        case .group: [("channel", RawJSON("group")), ("scope", room.audience.scope.map { RawJSON($0) })]
        case .direct(let seat): [("channel", RawJSON("direct")), ("to", RawJSON(seat))]
        }
    }

    func send(_ name: String, _ data: RawJSON, to: String?) async throws {
        guard RoomRules.isEventName(name), to.map({ (1...64).contains($0.utf16.count) }) ?? true else {
            throw PlayError("invalid_event")
        }
        var receiver = to
        if to == "@group" {
            guard let scope = room.audience.scope else { throw PlayError("group_changed") }
            receiver = "@group:" + scope
        }
        try await command("event", [("name", RawJSON(name)), ("data", data), ("to", receiver.map { RawJSON($0) })])
    }

    func setState(_ state: RawJSON, expecting version: Int?) async throws {
        try await command("state", [("state", state), ("expectedVersion", RawJSON(version ?? room.version))])
    }

    func voiceAccess() async throws -> RoomVoiceAccess {
        guard let access = try await command("voice") else { throw PlayError("voice_unavailable") }
        return try access.decoded()
    }

    func documents(in collection: String) throws -> any DocumentStore {
        guard RoomRules.isCollection(collection) else { throw PlayError.validationFailed }
        guard room.collections.contains(where: { $0.name == collection && $0.write == .group }) else {
            return service.documents(collection)
        }
        // A store that is still in use after a group change must not reach the new group.
        let scope = room.audience.scope
        return service.documents(collection, scope: scope) { [weak self] in
            await self?.isCurrentGroup(scope) ?? false
        }
    }

    private func isCurrentGroup(_ scope: String?) -> Bool {
        scope != nil && room.status == .connected && room.audience.scope == scope
    }
}

// MARK: The game of the room

extension RoomConnection {
    func people() async throws -> [RoomSeatProfile] { try await service.people() }

    func switchGame(to game: String) async throws {
        guard RoomRules.isGameID(game), !game.hasPrefix("link_") else { throw PlayError("invalid_game") }
        guard room.isHost else { throw PlayError("host_only") }
        guard !isStopped, room.status == .connected else { throw PlayError.offline }
        try await service.switchGame(to: game, generation: room.generation)
    }

    func follow() async throws -> RoomMove {
        guard isStopped, room.reason == PlayError.gameChanged.code else { throw PlayError.offline }
        return try await SeatMover(service: service, environment: environment).move()
    }
}
