/// Entering, following and leaving a room.
extension GameSession {
    typealias Progress = @Sendable (RoomWait) -> Void

    /// A game can only be in one room, and only one try to enter runs at a time.
    func enter(creating: Bool,
               _ call: @escaping @Sendable (any PlayService, @escaping Progress) async throws -> any RoomLink) async {
        guard game.online, let service, link == nil, entry == nil, !isClosed else { return }
        let entry = RoomEntry()
        self.entry = entry
        leaveReason = nil
        output.yield(.entering(true))
        sendView()

        var joined: (any RoomLink)?
        do {
            let new = try await entry.run { [output] in
                try await call(service) { wait in
                    if entry.isActive { output.yield(.waiting(wait)) }
                }
            }
            joined = new
            if creating, game.roomStartsFromSolo, entry.isActive {
                await loadSolo()
                if entry.isActive, let soloSave { try await new.setState(soloSave, expecting: nil) }
            }
            let first = await new.snapshot()
            if entry.isActive { begin(new, first, created: creating) }
        } catch {
            if entry.isActive, !(error is CancellationError), error as? PlayError != .cancelled {
                output.yield(.entryFailed(error as? PlayError ?? PlayError("unavailable")))
            }
        }
        // Nobody uses this seat. Others should not have to wait for it to time out.
        if let joined, joined !== link { Task { await joined.leave() } }
        if self.entry === entry { endEntry() }
    }

    /// Starts in a room that came here from another game. Meant for the time before the page is
    /// loaded, so that the room is the first thing the new game sees.
    /// - Returns: false when this session can not use it. The seat is then given back.
    @discardableResult
    public func take(_ arrived: any RoomLink) async -> Bool {
        let first = await arrived.snapshot()
        guard game.online, service != nil, link == nil, entry == nil, !isClosed else {
            Task { await arrived.leave() }
            return false
        }
        begin(arrived, first, created: false)
        return link != nil
    }

    public func cancelEntry() {
        guard let entry else { return }
        entry.cancel()
        endEntry()
    }

    private func endEntry() {
        entry = nil
        output.yield(.entering(false))
        if link == nil { sendView() }
    }

    private func begin(_ link: any RoomLink, _ first: RoomSnapshot, created: Bool) {
        self.link = link
        room = first
        newestVersion = first.version
        playsOpenly = service?.hasAccount == true && first.me.map { !$0.guest && $0.anonymous != true } ?? false
        nickname = first.me?.nickname
        sessionID = makeID()
        guard first.status != .closed else {
            leave(reason: first.reason ?? "closed")
            return
        }
        isCatchingUp = true
        roomEvents = Task { [weak self] in
            for await event in link.events { await self?.follow(event, from: link) }
        }
        output.yield(.entered(first, created: created))
        sendView()
    }

    /// Back to playing alone. Returns the room that still has to be told.
    @discardableResult
    func leave(reason: String?) -> (any RoomLink)? {
        guard let old = link else { return nil }
        let last = room
        link = nil
        room = nil
        roomEvents?.cancel()
        roomEvents = nil
        sessionID = makeID()
        leaveReason = reason.map(PageErrors.word)
        outbox.forgetRoom()
        output.yield(.left(reason: reason, last: last))
        if reason == PlayError.gameChanged.code {
            // The page goes with its game. A world to play alone in would only flash by.
            movedLink = old
        } else {
            sendView()
        }
        resumeAnswers { _ in true }
        return old
    }

    private func follow(_ event: RoomEvent, from source: any RoomLink) {
        guard source === link, let room else { return }
        switch event {
        case .snapshot(let next):
            change(from: room, to: next)
            newestVersion = max(newestVersion, next.version)
            resumeAnswers { $0 <= newestVersion }
        case .event(let sender, let name, let data, _):
            // The room sends everything back to its sender as well. The game knows its own moves.
            if name == "play", sender != room.selfID { send(.event(from: sender, data)) }
        case .signal(let sender, let name, let data):
            guard sender != room.selfID else { return }
            if name == "play" {
                send(.signal(from: sender, data))
            } else if name.hasPrefix("sync.") {
                send(.sync(from: sender, name: String(name.dropFirst(5)), data, session: sessionID))
            }
        case .chat(let message): output.yield(.chat(message))
        case .reaction(let reaction): output.yield(.reaction(reaction))
        case .data(let change): send(.data(change, session: sessionID))
        case .release(let notice): output.yield(.release(notice))
        }
    }

    /// The room answers a save right after it sent the new world, but the two take different ways
    /// here. A game that saves again as soon as it may needs the version from that world.
    func showWorld(of source: any RoomLink) async {
        let version = await source.snapshot().version
        guard source === link, version > newestVersion else { return }
        await withCheckedContinuation { waitingForWorld.append((version, $0)) }
    }

    private func resumeAnswers(where isReady: (Int) -> Bool) {
        let ready = waitingForWorld.filter { isReady($0.version) }
        waitingForWorld.removeAll { isReady($0.version) }
        for waiting in ready { waiting.continuation.resume() }
    }

    private func change(from old: RoomSnapshot, to new: RoomSnapshot) {
        // The stream still has what happened while entering. Going back to that would show the
        // host an empty world for a moment, and many games would then start a new one.
        if isCatchingUp, new.status == .connected, new.version < old.version { return }
        isCatchingUp = false
        room = new
        guard new.status != .closed else {
            leave(reason: new.reason ?? "closed")
            return
        }
        output.yield(.room(new))
        if GameView.isNews(new, after: old) { sendView() }
    }
}
