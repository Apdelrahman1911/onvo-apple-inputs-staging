/// The rules of room voice, without sound, clock or network. Events go in, effects come out.
///
/// Listening starts by itself. The microphone opens only after a tap, and everything that
/// ends it takes effect at once. Every connection and every capture has a number, so an
/// answer that comes too late is recognized and dropped.
public struct VoiceMachine: Sendable {
    public enum Link: Sendable, Equatable {
        case off
        case connecting
        case connected
        case reconnecting
        /// The room moved its voice to a new channel. The microphone choice is kept.
        case rotating
        case failed(VoiceIssue)
    }

    public enum Mic: Sendable, Equatable { case off, opening, live }

    enum Event {
        case seat(VoiceSeat?)
        /// The room moves to another game, and the service lets the call go on meanwhile.
        case moving
        case moveExpired(move: Int)
        case toggleMic
        case closeMic
        case retry
        case online(Bool)

        case granted(connection: Int, RoomVoiceAccess)
        case connected(connection: Int)
        case connectFailed(connection: Int, VoiceIssue)
        case reconnecting(connection: Int)
        case disconnected(connection: Int, channelDeleted: Bool)
        case rotationExpired(connection: Int)
        case wishExpired(wish: Int)

        case captured(capture: Int)
        case captureFailed(capture: Int, VoiceIssue)
        case published(connection: Int, capture: Int)
        case publishFailed(connection: Int, capture: Int)

        case interrupted
        case resumed(after: Duration, asAsked: Bool)
        case microphoneLost(VoiceIssue)
    }

    enum Effect: Equatable {
        case requestAccess(connection: Int)
        case connect(connection: Int, url: String, token: String)
        case disconnect(connection: Int)
        case startRotationTimer(connection: Int)
        case startWishTimer(wish: Int)
        case startMoveTimer(move: Int)
        case openMicrophone(capture: Int)
        case closeMicrophone(capture: Int)
        case publish(connection: Int, capture: Int, bitrate: Int)
        case unpublish(connection: Int)
    }

    /// How long a deleted channel may wait for the room to announce the next one.
    static let rotationPatience = Duration.milliseconds(1200)
    /// How long the room may be away before a microphone that was on stays off. Walking out of
    /// the Wi-Fi takes less, and somebody with the phone in a pocket would talk to nobody.
    static let wishPatience = Duration.seconds(15)
    /// How long a call may go on without its room while the game changes. The service ends it after ten seconds.
    static let movePatience = Duration.seconds(8)
    /// After Siri or an alarm people go on talking. After a real call they may have
    /// forgotten that the room was listening.
    static let interruptionPatience = Duration.seconds(30)

    private struct Connection {
        enum State: Equatable { case connecting, connected, reconnecting, rotating, failed(VoiceIssue) }

        let id: Int
        var seat: VoiceSeat
        var state = State.connecting
        var access: RoomVoiceAccess?
        /// The capture that was handed to the publisher, and whether it arrived.
        var outgoing: Int?
        var isPublished = false
    }

    /// One wish to speak, from the tap to its end. It outlives a change of the channel.
    private struct Capture {
        let id: Int
        var isRequested = false
        var isOpen = false
    }

    private(set) var micIssue: VoiceIssue?
    private(set) var isInterrupted = false
    private var seat: VoiceSeat?
    private var connection: Connection?
    private var capture: Capture?
    /// The microphone was on when the room lost its connection. It opens again with the room.
    private var wish: Int?
    /// The room is between two games. The seat and the call are those of the game before.
    private var move: Int?
    private var isOnline = true
    private var lastID = 0
    private var effects: [Effect] = []

    // MARK: Reading

    var link: Link {
        guard let seat else { return .off }
        guard seat.isConnected else { return .reconnecting }
        return switch connection?.state {
        case nil: .off
        case .connecting: .connecting
        case .connected: .connected
        case .reconnecting: .reconnecting
        case .rotating: .rotating
        case .failed(let issue): .failed(issue)
        }
    }

    var mic: Mic {
        guard let capture else { return wish == nil ? .off : .opening }
        let isLive = connection?.state == .connected && connection?.isPublished == true && connection?.outgoing == capture.id
        return isLive ? .live : .opening
    }

    var canSpeak: Bool { seat?.maySpeak == true }

    /// The device's audio is needed. It is held while the room reconnects or the phone is
    /// offline: without audio the system would suspend the app in the background, and the
    /// room would be lost.
    var needsAudio: Bool {
        guard seat != nil else { return false }
        if case .failed(let issue) = connection?.state { return issue == .offline }
        return true
    }

    /// Asked before the device opens: the tap may already be taken back.
    func mayOpen(capture id: Int) -> Bool { capture?.id == id && canSpeak }

    /// Asked when the turn of a publication comes: much can have happened while it waited.
    func mayPublish(connection id: Int, capture captureID: Int) -> Bool {
        connection?.id == id && mayOpen(capture: captureID)
    }

    // MARK: Events

    mutating func handle(_ event: Event) -> [Effect] {
        effects = []
        switch event {
        case .seat(let next): follow(next)
        case .moving: startMove()
        case .moveExpired(let id):
            if move == id { follow(nil) }
        case .toggleMic: toggleMic()
        case .closeMic:
            release()
            micIssue = nil
        case .retry: retry()
        case .online(let online):
            isOnline = online
            if online { retry() }

        case .granted(let id, let access): receive(access, for: id)
        case .connected(let id):
            // A repair can be reported as finished after its connection was given up.
            guard connection?.id == id, connection?.state == .connecting || connection?.state == .reconnecting else { break }
            connection?.state = .connected
            if wish != nil { ask() }
            speak()
        case .connectFailed(let id, let issue): fail(id, issue)
        case .reconnecting(let id):
            guard connection?.id == id, connection?.state == .connected else { break }
            connection?.state = .reconnecting
        case .disconnected(let id, let channelDeleted): lose(id, channelDeleted: channelDeleted)
        case .rotationExpired(let id):
            if connection?.state == .rotating { fail(id, .ended) }
        case .wishExpired(let id):
            if wish == id { failMicrophone(.microphoneInterrupted) }

        case .captured(let id): receiveCapture(id)
        case .captureFailed(let id, let issue):
            if capture?.id == id { failMicrophone(issue) }
        case .published(let connectionID, let captureID):
            guard connection?.id == connectionID, capture?.id == captureID else { break }
            connection?.isPublished = true
        case .publishFailed(let connectionID, let captureID):
            // During a rotation the old channel is gone and the capture waits for the next one.
            guard connection?.id == connectionID, capture?.id == captureID, connection?.state != .rotating else { break }
            failMicrophone(.sendFailed)

        case .interrupted:
            isInterrupted = true
            if wish != nil { failMicrophone(.microphoneInterrupted) }
        case .resumed(let pause, let asAsked):
            isInterrupted = false
            if capture != nil, !asAsked || pause > Self.interruptionPatience { failMicrophone(.microphoneInterrupted) }
        case .microphoneLost(let issue):
            if capture != nil { failMicrophone(issue) }
        }
        // The end of an interruption is only told to those who hold the audio.
        if !needsAudio { isInterrupted = false }
        return effects
    }

    // MARK: Following the room

    private mutating func follow(_ next: VoiceSeat?) {
        let previous = seat
        let wasMoving = move != nil
        move = nil
        seat = next
        guard let next, next.isConnected else { return pause(isSameSeat: next.map { previous?.isSame(as: $0) == true } ?? false) }
        if wasMoving, let current = connection, current.state == .connected || current.state == .reconnecting,
           next.continues(current.seat) {
            connection?.seat = next
            return
        }
        // Another game is another round with maybe other listeners. Nobody is heard there without a tap.
        let isNewSeat = previous.map { !next.isSame(as: $0) || next.generation != $0.generation } ?? false
        let channel = connection?.seat.channel ?? previous?.channel
        if isNewSeat || !next.maySpeak || (channel.map { $0 != next.channel } ?? false) { release() }
        // A failed attempt stays failed through changes of the roster. Only a new channel,
        // a tap or the return of the network starts another one.
        if let connection, connection.seat.hasSameMedia(as: next) { return }
        connect()
    }

    /// Only a call that is up may outlast its room for a moment. Nothing new starts meanwhile.
    private mutating func startMove() {
        guard let seat, seat.isConnected, seat.instance != nil, connection?.state == .connected else { return follow(nil) }
        // A microphone that is still on its way would open for a room that is gone.
        if capture != nil, mic != .live { release() }
        lastID += 1
        move = lastID
        effects.append(.startMoveTimer(move: lastID))
    }

    /// Without the room there is no voice. In the same seat a microphone that was on comes back.
    private mutating func pause(isSameSeat: Bool) {
        let kept = wish
        let wasAsked = capture != nil
        release()
        disconnect()
        micIssue = nil
        guard isSameSeat else { return }
        if let kept {
            wish = kept
        } else if wasAsked {
            lastID += 1
            wish = lastID
            effects.append(.startWishTimer(wish: lastID))
        }
    }

    // MARK: Connection

    private mutating func connect() {
        guard let seat, seat.isConnected else { return }
        disconnect()
        micIssue = nil
        lastID += 1
        connection = Connection(id: lastID, seat: seat)
        effects.append(.requestAccess(connection: lastID))
    }

    private mutating func disconnect() {
        guard let old = connection else { return }
        connection = nil
        if case .failed = old.state { return }
        effects.append(.disconnect(connection: old.id))
    }

    private mutating func retry() {
        if case .failed = connection?.state { connect() }
    }

    private mutating func receive(_ access: RoomVoiceAccess, for id: Int) {
        guard let current = connection, current.id == id else { return }
        guard access.revision == current.seat.revision else { return fail(id, .access) }
        connection?.access = access
        effects.append(.connect(connection: id, url: access.url, token: access.token))
    }

    private mutating func lose(_ id: Int, channelDeleted: Bool) {
        guard let current = connection, current.id == id else { return }
        // A moderator's action can close the channel just before the room announces the next
        // one. Wait for that, and open nothing new meanwhile.
        if channelDeleted, current.state == .connected || current.state == .reconnecting {
            connection?.state = .rotating
            connection?.outgoing = nil
            connection?.isPublished = false
            effects.append(.startRotationTimer(connection: id))
        } else if current.state != .rotating {
            fail(id, .ended)
        }
    }

    private mutating func fail(_ id: Int, _ issue: VoiceIssue) {
        guard let current = connection, current.id == id else { return }
        // Without a network nothing else can be expected, and the wish has its own end.
        let kept = isOnline ? nil : wish
        release()
        wish = kept
        disconnect()
        connection = current
        connection?.outgoing = nil
        connection?.isPublished = false
        connection?.state = .failed(isOnline ? issue : .offline)
    }

    // MARK: Microphone

    private mutating func toggleMic() {
        if capture != nil || wish != nil {
            release()
            micIssue = nil
            return
        }
        guard canSpeak, move == nil else { return }
        micIssue = nil
        ask()
        retry()
        speak()
    }

    private mutating func ask() {
        wish = nil
        lastID += 1
        capture = Capture(id: lastID)
    }

    /// Opens or publishes the microphone as soon as there is a connection to carry it. The
    /// system's question for permission therefore only appears when an answer is of use.
    private mutating func speak() {
        guard let capture, let current = connection, current.state == .connected, canSpeak else { return }
        guard let access = current.access, access.publish else { return failMicrophone(.listenOnly) }
        if capture.isOpen {
            guard current.outgoing == nil else { return }
            connection?.outgoing = capture.id
            effects.append(.publish(connection: current.id, capture: capture.id, bitrate: Self.bitrate(access.audioBitrate)))
        } else if !capture.isRequested {
            self.capture?.isRequested = true
            effects.append(.openMicrophone(capture: capture.id))
        }
    }

    private mutating func receiveCapture(_ id: Int) {
        guard capture?.id == id else {
            effects.append(.closeMicrophone(capture: id))
            return
        }
        capture?.isOpen = true
        speak()
    }

    /// Closes the device first and never waits for a server.
    private mutating func release() {
        wish = nil
        guard let old = capture else { return }
        capture = nil
        effects.append(.closeMicrophone(capture: old.id))
        guard let current = connection, current.outgoing != nil else { return }
        connection?.outgoing = nil
        connection?.isPublished = false
        effects.append(.unpublish(connection: current.id))
    }

    private mutating func failMicrophone(_ issue: VoiceIssue) {
        release()
        micIssue = issue
    }

    private static func bitrate(_ granted: Int?) -> Int {
        guard let granted, (16_000...128_000).contains(granted) else { return 40_000 }
        return granted
    }
}
