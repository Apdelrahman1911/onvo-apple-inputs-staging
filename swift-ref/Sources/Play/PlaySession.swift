import Foundation
import Observation
import OnvoPlay

/// One opened game, from the first tap until it is closed. Screens read it and call it;
/// `GameSession` underneath holds the rules.
@MainActor @Observable
final class PlaySession: Identifiable {
    enum Phase: Equatable {
        /// Fraction downloaded, when known. Nil while connecting or starting.
        case preparing(progress: Double?)
        case running
        case failed(PlayFailure)
    }

    let id = UUID()
    /// The card that runs. A restart for a new release replaces it.
    var game: Game { run.game }
    var phase: Phase { run.phase }
    /// The web view with the game, for the player's overlay. Nil until there is a page to show.
    var host: GameHost? { run.host }
    /// False for guests. They can join open rooms, but not host one or follow people.
    var hasAccount: Bool { run.hasAccount }
    /// The game has rooms. A private build of the creator never has.
    var isOnline: Bool { game.online && !isPreview }
    var isPreview: Bool { run.isPreview }

    // MARK: Room

    var room: RoomSnapshot? { status.room }
    private(set) var entry: RoomEntryState = .idle {
        didSet {
            guard entry.isBusy != oldValue.isBusy else { return }
            if !entry.isBusy { invited = nil }
            onActivity()
        }
    }
    /// The room of an invitation while the player is on the way into it, once it has answered.
    private(set) var invited: RoomListing?
    /// The host picked another game, and it is not in front of the player yet.
    private(set) var isSwitching = false
    /// The room this player lost on the way to its next game, to ask for the seat again.
    private(set) var missedRoom: RoomSnapshot?
    /// Why the last try to enter a room failed, for the form it came from. The next try clears it.
    private(set) var entryError: PlayError?
    /// How the last room ended without the player's wish, to offer the way back. Entering a room clears it.
    var ending: RoomEnding? { status.ending }
    /// Public profiles by seat. Guests and anonymous players are absent.
    var people: [String: RoomPerson] { roster.bySeat }
    /// The same people as lists of rooms show them, the host first. The public list knows less: it leaves out
    /// whoever turned off being seen, and the player sees everybody in their own room anyway.
    var faces: [RoomFace] {
        guard let room else { return [] }
        return room.seats.compactMap { seat in
            people[seat.id].map {
                RoomFace(isHost: seat.id == room.hostID, username: $0.username, displayName: $0.displayName, avatarUrl: $0.avatarUrl)
            }
        }
    }
    /// The accounts this player blocked. Nobody reads or hears them in a room either.
    var blockedAccounts: Set<String> = [] {
        didSet { if blockedAccounts != oldValue { applyBlocks() } }
    }
    /// My own public profile, for the identity choice before entering.
    private(set) var me: RoomPerson?
    var hostReturn: HostReturn? { status.hostReturn }
    let chat: RoomChatModel
    let voice: VoiceModel

    // MARK: Interface

    /// The player looks at the app right now.
    var isInFront: Bool { run.appState == .active }

    /// The open part of the sheet. A game may ask for one after a touch.
    var panel: PlayerPanel? {
        didSet { if panel != oldValue { panelChanged() } }
    }
    var notice: PlayNotice? {
        get { notices.current }
        set { notices.show(newValue) }
    }
    /// The seat in a room, or the wait for one, needs time in the background. With voice the
    /// audio already gives it.
    var needsBackgroundTime: Bool { (room != nil || entry.isBusy) && !voice.keepsAppRunning }
    /// A newer build is live. With `reloadAt` it restarts for everyone.
    var release: ReleaseNotice? { releases.notice }
    var hasLook: Bool { run.hasLook }
    var graphicsOptions: [String] { run.graphics.map(\.rawValue) }
    var settings: PlaySettings {
        didSet { if settings != oldValue { settingsChanged() } }
    }
    private(set) var hasSoloSave = false

    /// The account changed under the running game. Nobody else may go on with it.
    @ObservationIgnored var onAccountChange: () -> Void = {}
    /// The phase or `needsBackgroundTime` may have changed.
    @ObservationIgnored var onActivity: () -> Void = {}

    /// Worth a notification while the app is in the background.
    @ObservationIgnored var onNews: (RoomAlerts.News) -> Void = { _ in }

    // MARK: Parts

    let notices: PlayNotices
    private let run: GameRun
    private let status: RoomStatus
    private let roster: RoomPeople
    private let releases: ReleaseWatcher
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let account: any PlayAccount
    @ObservationIgnored private let store = PlaySettingsStore()
    /// The way into a room that waits for the game to run.
    @ObservationIgnored private var pendingEntry: PlayRequest.Entry?
    /// The room left the old game and is not in the new one yet. `room` still shows how it was.
    @ObservationIgnored private var isMoving = false
    @ObservationIgnored private var isSetUp = false
    /// The game was opened by itself, and not through an invitation or a room. As soon as it shows, the
    /// way to play with others does too: from inside a game nobody would find it.
    @ObservationIgnored private var offersRoom: Bool
    /// The room page came up by itself, so it also shows the way past it.
    private(set) var isRoomOffered = false
    /// Why the microphone went off while the player was outside the app.
    @ObservationIgnored var missedVoice: VoiceIssue?

    init(request: PlayRequest, api: OnvoAPI, identity: any PlayAccount, files: PlayFiles = .shared, time: PlayTime = .live) {
        self.api = api
        notices = PlayNotices(time: time)
        account = identity
        let settings = store.load(for: request.game.id)
        let run = GameRun(game: request.game, isPreview: request.isPreview, settings: settings,
                          api: api, account: identity, files: files, time: time)
        self.run = run
        self.settings = settings
        offersRoom = request.entry == .solo && !request.isPreview && request.game.online
        chat = RoomChatModel(send: { text, target, reply in try await run.current().session.chat(text, to: target, reply: reply) },
                             react: { emoji, message, target in try await run.current().session.react(emoji, to: message, in: target) })
        voice = VoiceModel(access: { try await run.current().session.voiceAccess() })
        roster = RoomPeople(lookUp: { try await run.current().session.people() })
        status = RoomStatus(time: time)
        releases = ReleaseWatcher(follow: ReleaseWatcher.stream(from: api), time: time)
        if request.entry != .solo, !request.isPreview {
            pendingEntry = request.entry
            entry = .entering(creating: request.entry.isCreating)
        }

        run.onEvent = { [weak self] in self?.handle($0) }
        run.onChange = { [weak self] in self?.runChanged() }
        run.onOffline = { [weak self] in
            self?.offersRoom = false
            self?.notice = PlayNotice(text: tr("player.load.offlineSaved"), icon: .offline)
        }
        status.notify = { [notices] in notices.offer($0) }
        status.onRequest = { [weak self] request in
            guard let self, let room else { return }
            onNews(.request(name: PlayerText.name(of: request), room: room.name))
        }
        status.isRoomVisible = { [weak self] in self?.panel == .room }
        roster.onNames = { [weak self] in
            self?.recognizeVoices()
            self?.applyBlocks()
            self?.nameSeats()
        }
        voice.onNews = { [weak self] in self?.voiceChanged($0) }
        voice.onActivity = { [weak self] in self?.onActivity() }
        releases.onRestart = { [weak self] in self?.restart() }
    }

    // MARK: Game

    /// Loads and runs the game. Called once by `PlayCenter`.
    /// Rooms only accept the build that is live now.
    func start() {
        nameSeats()
        run.launch(needsCurrent: pendingEntry != nil, fromRoom: pendingEntry != nil)
        if case .join(let room, _) = pendingEntry { lookUpInvitation(room) }
    }

    /// Its name, for the time the game still loads. The engine that joins comes later. The host may
    /// have changed the game since the invitation, and then that one is loaded instead.
    private func lookUpInvitation(_ room: String) {
        Task { [api, account, game] in
            let isMember = await account.sessionID() != nil
            guard let answer = try? await RoomLookup(api: api).info(room, of: game, isMember: isMember) else { return }
            // Another try may already be on its way.
            guard case .join(room, _) = pendingEntry else { return }
            invited = answer
            guard let current = answer.game, current != game.id, let card = try? await api.games.card(current, cache: false),
                  case .join(room, _) = pendingEntry else { return }
            run.end()
            run.launch(card, needsCurrent: true, fromRoom: true)
            settings = store.load(for: card.id)
        }
    }

    /// The way on from a failure, a stopped page or a new release. A room goes on when only
    /// the page has to come back.
    func reload() {
        let isOldBuild = release != nil || entryError?.code == "conflict"
        if run.engine == nil || isOldBuild { restart() } else { run.reloadPage() }
    }

    /// Starts over with the build that is live now. Its rooms are new ones.
    private func restart() {
        end()
        entryError = nil
        entry = .idle
        isSetUp = false
        run.launch(needsCurrent: true)
    }

    private func runChanged() {
        if phase == .running { isSwitching = false }
        if case .failed = phase {
            isSwitching = false
            if isMoving { missRoom() }
            if pendingEntry != nil { cancelEntry() }
            if panel != nil { panel = nil }
        }
        releases.setStreaming(phase == .running && room == nil && run.isPresented && run.appState == .active)
        onActivity()
        if offersRoom, phase == .running { offerRoom() }
    }

    /// Once for each time a game is opened, and only to those who can make a room.
    private func offerRoom() {
        offersRoom = false
        guard isOnline, hasAccount else { return }
        Task {
            // The game is seen first, so that it is clear what the room is for.
            try? await Task.sleep(for: .milliseconds(700))
            guard phase == .running, run.isPresented, panel == nil, room == nil, !entry.isBusy else { return }
            isRoomOffered = true
            panel = .room
        }
    }

    /// The size of the game and what covers it. Called on every change; the game is told while it runs.
    func setViewport(_ viewport: GameViewport) {
        if viewport != run.viewport { run.viewport = viewport }
    }

    /// The player is in front, or small above the tab bar.
    func setPresented(_ presented: Bool) {
        if !presented { panel = nil }
        run.isPresented = presented
    }

    func setAppState(_ state: GameRun.AppState) {
        run.appState = state
        guard state == .active else { return }
        if let missed = notices.takeMissed(), room == nil { notice = missed }
        tellMissedVoice()
    }

    private func panelChanged() {
        if panel != .room { isRoomOffered = false }
        if panel != nil {
            notice = nil
            refreshSoloSave()
        }
        run.isCovered = panel != nil
    }

    private func settingsChanged() {
        store.save(settings, for: game.id)
        run.settings = settings
    }

    /// Clears the save the game uses when it plays alone, and starts it again.
    func resetSoloSave() {
        guard room == nil, let session = run.engine?.session else { return }
        Task {
            await session.resetSoloSave()
            hasSoloSave = false
            run.reloadPage()
        }
    }

    private func refreshSoloSave() {
        guard let session = run.engine?.session else { return }
        Task { hasSoloSave = await session.hasSoloSave() }
    }

    func dismissRelease() { releases.dismiss() }

    // MARK: Events

    private func handle(_ event: SessionEvent) {
        switch event {
        case .ready: gameStarted()
        case .failed: break
        case .entering(let busy): enteringChanged(busy)
        // A cancelled try can still have an answer on its way.
        case .waiting(let wait): if entry.isBusy { entry = .waiting(wait) }
        case .entered(let room, let created): entered(room, created: created)
        case .room(let room): if status.update(room) { followRoom() }
        case .left(let reason, let last):
            if reason == PlayError.gameChanged.code { move(keepsCall: last?.keepsVoice == true) } else { left(reason: reason) }
        case .chat(let message):
            chat.receive(message, mine: message.from == room?.selfID, senderName: name(of: message.from))
        case .reaction(let reaction): chat.receive(reaction, mine: reaction.from == room?.selfID)
        case .release(let notice): releases.receive(notice)
        case .positions(let positions): voice.move(positions)
        case .panel(let request): gameAsked(for: request)
        case .entryFailed(let error): entryFailed(error)
        }
    }

    private func gameStarted() {
        if !isSetUp {
            isSetUp = true
            voice.owner = run.accountID
            releases.run(run.engine?.game)
            runChanged()
            recordPlay()
            loadMe()
        }
        if let way = pendingEntry {
            pendingEntry = nil
            enter(way)
        }
    }

    /// Only for members and games in the Store.
    var countsAsPlay: Bool { hasAccount && !isPreview && !game.isLink }

    private func recordPlay() {
        guard countsAsPlay, !OnvoConfig.activityV2 else { return }
        Task { [api, game] in try? await api.library.recordPlay(game.id, version: game.version) }
    }

    private func loadMe() {
        guard hasAccount, isOnline, let service = run.engine?.service else { return }
        Task {
            me = try? await service.me()
            nameSeats()
        }
    }

    /// The game calls people what the player's own screens call them.
    private func nameSeats() {
        var names = SeatNames(profiles: people.mapValues(\.name), own: me?.name)
        // The place stays open. Every seat puts its own code there.
        names.player = tr("player.member.player", ["code": "{code}"])
        names.guest = tr("player.member.guest", ["code": "{code}"])
        names.anonymous = tr("player.member.anonymous", ["code": "{code}"])
        run.names = names
    }

    private func enteringChanged(_ busy: Bool) {
        if !busy { entry = .idle } else if !entry.isBusy { entry = .entering(creating: false) }
    }

    // MARK: The next game of the room

    /// The host picked another game. Everybody keeps the seat, the people, the chat and the voice.
    private func move(keepsCall: Bool) {
        isMoving = true
        isSetUp = false
        panel = nil
        releases.stop()
        voice.leaveGame(keepsCall: keepsCall)
        status.startMove()
        run.follow()
        followRoom()
        isSwitching = true
    }

    /// The seat is there. The game itself may still load.
    private func moved(in room: RoomSnapshot) {
        isMoving = false
        settings = store.load(for: game.id)
        status.finishMove(in: room)
        followRoom()
        onNews(.switched(room: room.name, game: PlayerText.title(of: game)))
    }

    private func missRoom() {
        isMoving = false
        missedRoom = room
        status.leave(reason: nil)
        chat.reset()
        followRoom()
    }

    private func entered(_ room: RoomSnapshot, created: Bool) {
        if isMoving { return moved(in: room) }
        let hasWaited = if case .waiting = entry { true } else { false }
        entry = .idle
        entryError = nil
        // A minimized game stays small. Whoever made the room from its sheet goes on there.
        panel = created && (run.isPresented || panel == .room) ? .room : nil
        status.enter(room, created: created)
        if hasWaited { onNews(.admitted(room: room.name)) }
        Haptics.play(.success)
        followRoom()
    }

    private func left(reason: String?) {
        // `leaveRoomNow()` may have been here before the event.
        guard room != nil || reason != nil else { return }
        let last = room?.name
        status.leave(reason: reason)
        chat.reset()
        panel = nil
        followRoom()
        guard let reason else { return }
        Haptics.play(.warning)
        if let last, PlayerWords.isRoomOver(reason) { onNews(.ended(room: last)) }
        // The page about it says more than a line could, and waits for the player.
        guard status.ending?.isOver != true else { return }
        let message = PlayNotice(text: tr(PlayerWords.ending(reason)), tone: .bad)
        notice = message
        if !isInFront { notices.keepForReturn(message) }
    }

    /// Everything that hangs on the room, after any change of it.
    private func followRoom() {
        roster.follow(room)
        chat.update(room: room)
        // Between two games the voice goes its own way.
        if !isMoving { voice.update(room: room, title: game.title, coverURL: game.images.first.flatMap(URL.init)) }
        recognizeVoices()
        applyBlocks()
        nameSeats()
        run.isInRoom = room != nil
        run.isRoomOver = ending?.isOver == true
        runChanged()
    }

    private func applyBlocks() {
        let seats = Set(people.filter { blockedAccounts.contains($0.value.id) }.keys)
        chat.setBlocked(seats, in: room)
        voice.setBlocked(seats)
    }

    /// The game only opens the shared interface. The player still decides what happens there.
    private func gameAsked(for request: GamePanelRequest) {
        guard isOnline, run.isInteractive else { return }
        switch request {
        case .room: panel = .room
        case .chat: panel = .chat
        case .profile(let seat): if people[seat] != nil { panel = .profile(seat: seat) }
        }
    }

    private func entryFailed(_ error: PlayError) {
        entry = .idle
        if error == .sessionChanged { return onAccountChange() }
        guard error != .cancelled else { return }
        entryError = error
        Haptics.play(.failure)
        // The form shows it where the player looks.
        if panel != .room { notice = PlayNotice(text: PlayerText.error(error), icon: .alert, tone: .bad) }
    }

    // MARK: Room actions

    /// "Lina", "@lina", "Guest 4F2A": the same names the browser player shows.
    func name(of seat: String) -> String { roster.name(of: seat, in: room) }

    func createRoom(_ options: RoomOptions) { enter(.create(options)) }
    func joinRoom(_ id: String, options: RoomJoinOptions = RoomJoinOptions()) { enter(.join(room: id, options)) }

    /// A game that still starts gets there as soon as it listens.
    func enter(_ way: PlayRequest.Entry) {
        guard way != .solo, isOnline, room == nil else { return }
        entryError = nil
        status.clearEnding()
        entry = .entering(creating: way.isCreating)
        offersRoom = false
        guard run.isReady, let session = run.engine?.session else {
            pendingEntry = way
            return
        }
        Task {
            switch way {
            case .solo: break
            case .create(let options): await session.createRoom(options)
            case .join(let id, let options): await session.joinRoom(id, options)
            }
        }
    }

    func cancelEntry() {
        pendingEntry = nil
        entry = .idle
        guard let session = run.engine?.session else { return }
        Task { await session.cancelEntry() }
    }

    func leaveRoom() { Task { await leaveRoomNow() } }

    /// Returns when the service knows about it, so that the next room can follow.
    func leaveRoomNow() async {
        guard let engine = run.engine, let left = room else { return }
        await engine.session.leaveRoom()
        // The event takes another way here. The next room can not wait for it.
        if room?.id == left.id { self.left(reason: nil) }
        // Only the login that owns the room is told that it may come back.
        guard left.isHost, let info = try? await engine.service.info(room: left.id), run.engine === engine else { return }
        status.holdOwnRoom(info)
    }

    /// Sends a room command. A refusal becomes a notice and is also thrown for forms that show it.
    func perform(_ command: RoomCommand) async throws {
        do {
            try await run.current().session.perform(command)
        } catch {
            notice = PlayNotice(text: PlayerText.error(error, inRoom: room != nil), icon: .alert, tone: .bad)
            Haptics.play(.failure)
            throw error
        }
    }

    /// Takes everybody in the room to another game. The room itself says when it happens.
    func switchGame(to game: Game) async throws { try await run.current().session.switchGame(to: game.id) }

    func publicRooms() async throws -> [RoomListing] { try await run.current().service.rooms() }
    func roomInfo(_ id: String) async throws -> RoomListing { try await run.current().service.info(room: id) }
    func benefits() async throws -> RoomBenefits { try await run.current().service.benefits() }

    /// The network path changed, or the app came back.
    func reconnectNow() {
        guard room != nil, let session = run.engine?.session else { return }
        Task { await session.reconnectNow() }
    }

    /// True when another account is signed in than the one that opened the game.
    func hasOtherAccount() async -> Bool { await run.hasOtherAccount() }

    // MARK: End

    /// Leaves the room, ends the page and lets go of everything.
    /// - Returns: when the service knows that the seat is free.
    @discardableResult
    func close() -> Task<Void, Never> {
        let closing = end()
        notices.stop()
        voice.stop()
        return closing
    }

    @discardableResult
    private func end() -> Task<Void, Never> {
        isMoving = false
        isSwitching = false
        pendingEntry = nil
        panel = nil
        let ending = run.end()
        releases.stop()
        status.stop()
        chat.reset()
        followRoom()
        return ending
    }
}

private extension PlayRequest.Entry {
    var isCreating: Bool { if case .create = self { true } else { false } }
}
