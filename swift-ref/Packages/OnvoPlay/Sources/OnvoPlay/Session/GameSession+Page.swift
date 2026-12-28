/// What the page is told, and what it may ask for.
extension GameSession {
    static let maxPayloadBytes = 8192

    // MARK: To the page

    func send(_ message: PageMessage) {
        guard pageState != .none else { return }
        outbox.add(message.kind, message.json.text)
    }

    func sendView() {
        guard isSoloLoaded else { return }
        let view = if let room {
            GameView.json(room, session: sessionID, names: names)
        } else {
            GameView.json(GameView.Solo(session: sessionID, seat: soloSeat, isEntering: entry != nil,
                                        isSignedIn: playsOpenly, name: soloName,
                                        leaveReason: leaveReason, save: soloSave, version: soloVersion))
        }
        send(.view(view, storageMode: documents.mode))
    }

    private var soloName: String { names.name(ofSolo: soloSeat, isOpen: playsOpenly, nickname: nickname) }

    /// The names the game knows, in the order of its seats.
    var shownNames: [String] {
        guard let room else { return [soloName] }
        return room.members.map { names.name(of: $0, isSelf: $0.id == room.selfID) }
    }

    /// Settings only reach a game that is running, and only when they changed.
    func tell(_ message: PageMessage) {
        guard pageState == .running, told[message.kind] != message.json else { return }
        told[message.kind] = message.json
        send(message)
    }

    func tellGraphics() {
        let offered = graphicsNames.compactMap { name in graphics[name].map { (name, $0) } }
        if !offered.isEmpty { tell(.graphics(offered)) }
    }

    /// A page that has just started knows none of the settings.
    private func tellEverything() {
        tellGraphics()
        if let isSoundOn { tell(.sound(isSoundOn)) }
        if hasLook, let look { tell(.look(x: look.x, y: look.y)) }
        if let viewport { tell(.viewport(viewport)) }
        if let isFocused { tell(.focus(isFocused)) }
    }

    // MARK: From the page

    func handle(_ message: PageInbox.Message) {
        guard message.page == pageNumber, let command = try? JSONSlices(message.text) else { return }
        let type = command.string("type")
        switch (pageState, type) {
        case (.starting, "ready"): started(command)
        case (.starting, "failure"):
            pageState = .failed
            output.yield(.failed)
        case (.running, "room"), (.running, "chat"), (.running, "profile"):
            if message.gesture { openPanel(type, command) }
        case (.running, "positions"): spread(command)
        case (.running, "signal"), (.running, "sync"): move(type, command)
        case (.running, _): run(type, command)
        default: break
        }
    }

    private func started(_ command: JSONSlices) {
        pageState = .running
        hasLook = command.value("hasLook")?.bool == true
        let names = command.value("graphics")?.array ?? []
        graphicsNames = names.prefix(8).compactMap(\.string).filter { $0.utf16.count < 24 }
        output.yield(.ready(hasLook: hasLook, graphics: graphicsNames))
        tellEverything()
    }

    /// The game may only point at the shared interface, and only for a player who just touched it.
    private func openPanel(_ type: String?, _ command: JSONSlices) {
        guard game.online, service != nil, isFocused != false, command.string("session") == sessionID else { return }
        switch type {
        case "room": output.yield(.panel(.room))
        case "chat": output.yield(.panel(.chat))
        default:
            guard let seat = command.string("seat"), room?.member(seat) != nil else { return }
            output.yield(.panel(.profile(seat: seat)))
        }
    }

    private func spread(_ command: JSONSlices) {
        guard command.string("session") == sessionID, limits.takePositions(now()),
              let room, let positions = command.value("positions") else { return }
        guard case .object(let entries) = positions else { return }
        // One pass over what the page sent, however long it is.
        let seats = Set(room.members.map(\.id))
        var points: [String: [Double]] = [:]
        for entry in entries {
            guard let values = entry.value.array, (2 ... 3).contains(values.count) else { continue }
            let point = values.compactMap(\.double), seat = entry.key.value
            if point.count == values.count, seats.contains(seat) { points[seat] = point }
        }
        if !points.isEmpty { output.yield(.positions(points)) }
    }

    /// Signals have no answer. One that is refused is lost, like one the network drops.
    private func move(_ type: String?, _ command: JSONSlices) {
        guard limits.takeMotion(now()), let link, let room, command.string("session") == sessionID,
              let data = command["payload"], let target = try? Target(command) else { return }
        if target != .everyone {
            guard target == .group, let scope = room.audience.scope, scope == command.string("groupScope") else { return }
        }
        let toGroup = target == .group
        if type == "signal" {
            start { _ in _ = try? await link.signal("play", data, toGroup: toGroup) }
        } else if let name = command.string("name"), name.utf8.count <= 59, RoomRules.isEventName(name) {
            start { _ in _ = try? await link.sync("sync." + name, data, toGroup: toGroup) }
        }
    }

    /// Everything reaches the room in the order the game sent it, without waiting for answers.
    /// That holds because `work` runs on this actor, whose tasks start in order, and goes straight
    /// to the room, which is an actor too. A step on any other thread would mix them up, and an
    /// old position could then replace a newer one.
    private func start(_ work: @escaping @Sendable (isolated GameSession) async -> Void) {
        Task { await work(self) }
    }

    // MARK: Commands with an answer

    private func run(_ type: String?, _ command: JSONSlices) {
        guard let id = command.value("id")?.int else { return }
        guard limits.takeCommand(now()) else { return send(.refusal(id, "rate_limit")) }
        do {
            guard command.string("session") == sessionID else { throw PlayError.sessionChanged }
            // On the way into a room a late command for it must not end up in the solo save.
            if link == nil, entry != nil, type == "save" || type == "event" { throw PlayError("joining") }
            switch type {
            case "storage": try store(command["payload"], id: id)
            case "event": try emit(checkedPayload(command), id: id)
            case "save": try save(checkedPayload(command), version: command["version"], id: id)
            default: throw PlayError("invalid_command")
            }
        } catch {
            send(.refusal(id, PageErrors.command(error)))
        }
    }

    private func checkedPayload(_ command: JSONSlices) throws -> RawJSON {
        guard let payload = command["payload"], payload.byteCount <= Self.maxPayloadBytes else { throw PlayError("too_large") }
        return payload
    }

    /// Answers when the work is done. A page that was replaced meanwhile gets no answer, because
    /// the next one counts its commands from one again.
    private func answer(_ id: Int, _ work: @escaping @Sendable (isolated GameSession) async throws -> RawJSON?) {
        let number = pageNumber
        start { session in
            let message: PageMessage
            do {
                message = .answer(id, try await work(session))
            } catch {
                message = .refusal(id, PageErrors.command(error))
            }
            if number == session.pageNumber { session.send(message) }
        }
    }

    private func emit(_ payload: RawJSON, id: Int) throws {
        guard let link, let room else { throw PlayError.offline }
        guard let fields = try? JSONSlices(payload), let data = fields["data"] else { throw PlayError("invalid_event") }
        let receiver: String?
        switch try Target(fields) {
        case .everyone: receiver = nil
        case .seat(let seat): receiver = seat
        case .group:
            guard let scope = room.audience.scope, scope == fields.string("groupScope") else { throw PlayError("group_changed") }
            // Named, because the player may be in another group before this gets there.
            receiver = "@group:" + scope
        }
        answer(id) { _ in
            try await link.send("play", data, to: receiver)
            return nil
        }
    }

    private func save(_ payload: RawJSON, version: RawJSON?, id: Int) throws {
        let expected = version.flatMap { try? JSONValue($0) }?.int
        guard let link, let room else {
            guard expected == soloVersion else { throw PlayError("stale_version") }
            saveSolo(payload)
            return send(.answer(id, nil))
        }
        guard room.isHost else { throw PlayError("host_only") }
        guard let expected else { throw PlayError("stale_version") }
        answer(id) { session in
            try await link.setState(payload, expecting: expected)
            await session.showWorld(of: link)
            return nil
        }
    }

    // MARK: Storage

    private func store(_ payload: RawJSON?, id: Int) throws {
        let request = try StorageRequest(payload), asked = sessionID
        guard isCurrentGroup(request) else { throw PlayError("group_changed") }
        guard limits.beginStorage(now()) else { throw PlayError("rate_limited") }
        answer(id) { try await $0.documents(for: request, asked: asked) }
    }

    /// The result may only reach the world, and the group, that asked for it.
    private func documents(for request: StorageRequest, asked: String) async throws -> RawJSON {
        defer { limits.endStorage() }
        let result: RawJSON
        do {
            // Documents of a room need the room. They are not a way around a lost connection.
            result = try await documents.run(request, in: room?.status == .connected ? link : nil)
        } catch {
            throw PageErrors.storage(error)
        }
        guard asked == sessionID else { throw PlayError.sessionChanged }
        guard isCurrentGroup(request) else { throw PlayError("group_changed") }
        return result
    }

    private func isCurrentGroup(_ request: StorageRequest) -> Bool {
        guard case .room(let name) = request.scope, let room,
              room.collections.contains(where: { $0.name == name && $0.write == .group }) else { return true }
        return request.groupScope == room.audience.scope
    }
}

/// Whom a message is for.
private enum Target: Equatable {
    case everyone
    case group
    case seat(String)

    /// Anything JavaScript counts as false is everyone.
    init(_ fields: JSONSlices) throws {
        guard let to = fields["to"] else {
            self = .everyone
            return
        }
        switch try? JSONValue(to) {
        case .null, .bool(false), .number(0): self = .everyone
        case .string(let text):
            let seat = text.value
            guard seat.utf16.count <= 64 else { throw PlayError("invalid_event") }
            self = seat.isEmpty ? .everyone : seat == "@group" ? .group : .seat(seat)
        default: throw PlayError("invalid_event")
        }
    }
}
