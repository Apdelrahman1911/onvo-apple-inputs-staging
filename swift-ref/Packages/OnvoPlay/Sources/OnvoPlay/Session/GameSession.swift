import Foundation

/// The trusted side of a running game. It owns the solo save, the room and every rule
/// about what the page may ask for. The page is untrusted: whatever arrives from it is
/// checked, limited and tied to the session it was sent in.
public actor GameSession {
    /// The life of one document in the web view.
    enum Page {
        case none
        /// It has its view, and its code is starting.
        case starting
        case running
        case failed
    }

    /// Messages for the page as JSON objects, in order. Made for one consumer.
    public nonisolated let page: AsyncStream<String>
    /// What happened, for the app. Made for one consumer.
    public nonisolated let events: AsyncStream<SessionEvent>

    let game: PlayGame
    let service: (any PlayService)?
    nonisolated let output: AsyncStream<SessionEvent>.Continuation
    let inbox = PageInbox()
    let outbox = PageOutbox()
    let now: @Sendable () -> Double
    let makeID: @Sendable () -> String
    var isClosed = false

    // The page
    var pageNumber = 0
    var pageState = Page.none
    var limits = PageLimits()
    let documents: PageDocuments
    var hasLook = false
    var graphicsNames: [String] = []
    var viewport: GameViewport?
    var isFocused: Bool?
    var isSoundOn: Bool?
    var look: (x: Double, y: Double)?
    var graphics: [String: GraphicsValue] = [:]
    /// What the page heard last, so that it hears of each change once.
    var told: [PageOutbox.Kind: RawJSON] = [:]

    // Playing alone
    let soloStore: any SoloSaveStore
    let soloLoading: Task<RawJSON?, Never>
    var isSoloLoaded = false
    var soloSave: RawJSON?
    var soloVersion = 0
    let soloSeat: String
    var unwritten: SoloChange?
    var writing: Task<Void, Never>?
    var leaveReason: String?
    /// How the player showed up last. Before the first room that is as whoever opened the game.
    var playsOpenly: Bool
    /// The nickname from the last room.
    var nickname: String?
    var names = SeatNames()

    // The room
    /// Changes whenever the game moves between solo and a room. Messages carry it, so a late
    /// one cannot act on the wrong world.
    var sessionID: String
    var link: (any RoomLink)?
    /// The seat in a room that went on with another game, until it is taken along.
    var movedLink: (any RoomLink)?
    var room: RoomSnapshot?
    var roomEvents: Task<Void, Never>?
    var entry: RoomEntry?
    /// Set while the stream may still hold snapshots from before the one the game started with.
    var isCatchingUp = false
    /// The newest version of the room's world that was followed, also when it went back since.
    var newestVersion = 0
    /// Answers that wait until the game has the world they are about.
    var waitingForWorld: [(version: Int, continuation: CheckedContinuation<Void, Never>)] = []

    /// - Parameters:
    ///   - device: documents for guests, previews and signed-out players.
    ///   - service: nil when the game plays offline only.
    public init(game: PlayGame, service: (any PlayService)?, device: any DocumentStore, solo: any SoloSaveStore) {
        let start = ContinuousClock.now
        self.init(game: game, service: service, device: device, solo: solo, now: {
            (ContinuousClock.now - start) / .milliseconds(1)
        }, makeID: { UUID().uuidString.lowercased() })
    }

    /// - Parameter now: milliseconds from any fixed point.
    init(game: PlayGame, service: (any PlayService)?, device: any DocumentStore, solo: any SoloSaveStore,
         now: @escaping @Sendable () -> Double, makeID: @escaping @Sendable () -> String) {
        self.game = game
        self.service = service
        self.now = now
        self.makeID = makeID
        playsOpenly = service?.hasAccount ?? false
        soloStore = solo
        soloLoading = Task { await solo.load() }
        documents = PageDocuments(game: game, service: service, device: device)
        soloSeat = makeID()
        sessionID = makeID()
        page = outbox.messages()
        (events, output) = AsyncStream.makeStream()
        Task(priority: .userInitiated) { [weak self, inbox] in
            for await message in inbox.messages {
                inbox.took(message)
                await self?.handle(message)
            }
        }
    }

    deinit {
        inbox.finish()
        outbox.finish()
        output.finish()
    }

    // MARK: Page

    /// A message from the page, in the order it was sent.
    /// - Parameter gesture: the page had a recent touch when it sent this.
    public nonisolated func receive(_ message: String, gesture: Bool) { inbox.add(message, gesture: gesture) }

    /// The document is loaded and its port is connected. Sends the first view, which mounts the game.
    public func pageConnected() async {
        guard !isClosed else { return }
        replacePage(with: .starting)
        let number = pageNumber
        await loadSolo()
        if number == pageNumber { sendView() }
    }

    /// The document went away or is about to be replaced. The room stays; the next page gets a fresh view.
    public func pageLost() { replacePage(with: .none) }

    private func replacePage(with state: Page) {
        pageNumber = inbox.startPage()
        pageState = state
        outbox.clear()
        told = [:]
    }

    /// While suspended, the newest view and positions are kept and events are held up to a limit.
    public func setPageSuspended(_ suspended: Bool) { outbox.setSuspended(suspended) }

    public func setViewport(_ viewport: GameViewport) {
        self.viewport = viewport
        tell(.viewport(viewport))
    }

    public func setFocus(_ active: Bool) {
        isFocused = active
        tell(.focus(active))
    }

    public func setSound(_ enabled: Bool) {
        isSoundOn = enabled
        tell(.sound(enabled))
    }

    /// Camera direction, for games that report `hasLook`: 1 as designed, -1 inverted.
    public func setLook(x: Double, y: Double) {
        look = (x, y)
        if hasLook { tell(.look(x: x, y: y)) }
    }

    public func setGraphics(_ settings: [String: GraphicsValue]) {
        graphics = settings
        tellGraphics()
    }

    /// Profiles arrive after the people do. The game hears of it when a name on its screen changes.
    public func setNames(_ names: SeatNames) {
        let shown = shownNames
        self.names = names
        if shownNames != shown { sendView() }
    }

    // MARK: Room

    public func currentRoom() -> RoomSnapshot? { room }

    public func createRoom(_ options: RoomOptions) async {
        await enter(creating: true) { try await $0.create(options, progress: $1) }
    }

    public func joinRoom(_ id: String, _ options: RoomJoinOptions) async {
        await enter(creating: false) { try await $0.join(id, options, progress: $1) }
    }

    /// Takes everybody to another game. The room then ends here with `game_changed`.
    public func switchGame(to game: String) async throws { try await currentLink().switchGame(to: game) }

    /// After `game_changed`: the room in its new game, for a session of that game. It is this
    /// player's seat, so whoever asks has to use it or leave it.
    public func followRoom() async throws -> RoomMove {
        guard let movedLink else { throw PlayError.offline }
        return try await movedLink.follow()
    }

    public func leaveRoom() async {
        cancelEntry()
        await leave(reason: nil)?.leave()
    }

    public func perform(_ command: RoomCommand) async throws { try await currentLink().perform(command) }
    public func chat(_ text: String, to target: RoomChatTarget, reply: String? = nil) async throws {
        try await currentLink().chat(text, to: target, reply: reply)
    }
    public func react(_ emoji: String?, to message: String, in target: RoomChatTarget) async throws {
        try await currentLink().react(emoji, to: message, in: target)
    }
    public func voiceAccess() async throws -> RoomVoiceAccess { try await currentLink().voiceAccess() }
    /// Public profiles of the people in the room, by seat.
    public func people() async throws -> [RoomSeatProfile] { try await currentLink().people() }
    public func reconnectNow() async { await link?.reconnectNow() }

    private func currentLink() throws -> any RoomLink {
        guard let link else { throw PlayError.offline }
        return link
    }

    /// Leaves the room, ends both streams and refuses everything after that.
    public func close() async {
        guard !isClosed else { return }
        isClosed = true
        replacePage(with: .none)
        inbox.finish()
        outbox.finish()
        entry?.cancel()
        entry = nil
        let departing = leave(reason: nil)
        output.finish()
        await writing?.value
        await departing?.leave()
    }
}
