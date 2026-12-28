import Observation
import OnvoPlay
import UIKit

/// How to open a game.
struct PlayRequest: Equatable, Identifiable {
    enum Entry: Equatable {
        /// Start playing alone. Rooms are offered inside the player.
        case solo
        case join(room: String, RoomJoinOptions)
        case create(RoomOptions)
    }

    let id = UUID()
    let game: Game
    var entry: Entry = .solo
    /// A private build of the creator's own. It runs alone, does not count as a play and has
    /// saves of its own.
    var isPreview = false

    static func == (a: PlayRequest, b: PlayRequest) -> Bool { a.id == b.id }
}

/// Owns the one running game. It lives above the tabs, so the game, its room and its
/// voice survive navigation, minimizing and the app going to the background.
@MainActor @Observable
final class PlayCenter {
    enum Stage: Equatable {
        case none
        case fullScreen
        /// The room and voice go on. A game played alone is paused and can come back at once.
        case minimized
    }

    private(set) var stage: Stage = .none
    private(set) var session: PlaySession?
    /// Opening this would end the room the player is in. The shell asks first, then calls
    /// `confirmSwitch()` or clears it.
    var pendingSwitch: PlayRequest?
    /// The own room ends then, because its host is outside the app and nothing keeps the app running.
    private(set) var closesAt: Date?
    /// Grows with every game that was downloaded ahead, for screens that show what is stored.
    private(set) var finishedDownloads = 0

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let account: any PlayAccount
    @ObservationIgnored private let files: PlayFiles
    @ObservationIgnored private let network = PlayNetwork()
    @ObservationIgnored private let screen = PlayScreen()
    @ObservationIgnored private let seat = SeatKeeper()
    @ObservationIgnored private let alerts = RoomAlerts()
    @ObservationIgnored private var island: IslandCenter?
    /// The room whose host was promised a reminder since the app left the front.
    @ObservationIgnored private var remindedRoom: String?
    @ObservationIgnored private var isInBackground = false
    /// Builds the player removed. They only come back to be played.
    @ObservationIgnored private var removedDownloads: Set<String> = []
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    init(api: OnvoAPI, identity: any PlayAccount, files: PlayFiles = .shared) {
        self.api = api
        account = identity
        self.files = files
        network.onChange = { [weak self] in self?.session?.reconnectNow() }
        observe(UIApplication.didBecomeActiveNotification) { $0.becameActive() }
        observe(UIApplication.willResignActiveNotification) { $0.session?.setAppState(.inactive) }
        observe(UIApplication.didEnterBackgroundNotification) { $0.enteredBackground() }
        observe(UIApplication.willTerminateNotification) { $0.isClosing() }
        island = IslandCenter(play: self)
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    // MARK: Opening

    /// Opens a game. The game that is already running is brought back instead of restarted.
    func open(_ request: PlayRequest) {
        // An invitation can be older than the game this room plays by now.
        if case .join(let id, _) = request.entry, id == session?.room?.id { return expand() }
        guard let session, isRunning(request, in: session) else {
            if session?.room != nil { pendingSwitch = request } else { replaceSession(request) }
            return
        }
        if leadsElsewhere(request.entry, from: session.room) {
            pendingSwitch = request
            return
        }
        expand()
        session.enter(request.entry)
    }

    func play(_ game: Game) { open(PlayRequest(game: game)) }
    func join(room id: String, of game: Game, options: RoomJoinOptions = RoomJoinOptions()) {
        open(PlayRequest(game: game, entry: .join(room: id, options)))
    }
    func createRoom(_ options: RoomOptions, in game: Game) {
        open(PlayRequest(game: game, entry: .create(options)))
    }
    /// Plays a build that is not in the Store.
    func preview(_ build: Game) { open(PlayRequest(game: build, isPreview: true)) }

    func confirmSwitch() {
        guard let request = pendingSwitch else { return }
        pendingSwitch = nil
        guard let session, isRunning(request, in: session) else { return replaceSession(request) }
        expand()
        Task {
            await session.leaveRoomNow()
            if self.session === session { session.enter(request.entry) }
        }
    }

    /// A failed game is opened from the start, unless its room still goes on. A private build
    /// is not the Store's.
    private func isRunning(_ request: PlayRequest, in session: PlaySession) -> Bool {
        if case .failed = session.phase, session.room == nil { return false }
        return session.game.id == request.game.id && session.isPreview == request.isPreview
            && (!request.isPreview || session.game.version == request.game.version)
    }

    private func leadsElsewhere(_ entry: PlayRequest.Entry, from room: RoomSnapshot?) -> Bool {
        guard let room else { return false }
        switch entry {
        case .solo: return false
        case .join(let id, _): return id != room.id
        case .create: return true
        }
    }

    private func replaceSession(_ request: PlayRequest) {
        if let session { end(session) }
        pendingSwitch = nil
        let session = PlaySession(request: request, api: api, identity: account, files: files)
        session.onAccountChange = { [weak self] in self?.close() }
        session.onActivity = { [weak self] in self?.activityChanged() }
        session.onNews = { [weak self, weak session] in
            guard let self, let session, isInBackground else { return }
            alerts.show($0, title: PlayerText.title(of: session.game), room: session.room?.id, game: session.game.id)
        }
        self.session = session
        screen.takeAudio()
        setStage(.fullScreen)
        session.start()
    }

    // MARK: Stage

    func minimize() {
        if session != nil { setStage(.minimized) }
    }

    func expand() {
        if session != nil { setStage(.fullScreen) }
    }

    /// Leaves the room and ends the game.
    func close() {
        pendingSwitch = nil
        guard let session else { return }
        end(session)
        self.session = nil
        setStage(.none)
        screen.returnAudio()
        letGoOfSeat()
    }

    /// The room hears of the departure even when the app goes away right now. The time for that
    /// is asked for separately, because the next game may already need the seat keeper.
    private func end(_ session: PlaySession) {
        let farewell = SeatKeeper()
        farewell.begin()
        let closing = session.close()
        Task {
            await closing.value
            farewell.end()
        }
    }

    private func setStage(_ new: Stage) {
        stage = new
        session?.setPresented(new == .fullScreen)
        updateScreen()
    }

    private func updateScreen() {
        let game = stage == .fullScreen ? session?.game : nil
        var isStuck = false
        if case .failed = session?.phase { isStuck = true }
        // Nobody plays a game that did not start. The phone may go to sleep over the message.
        screen.show(game.map { PlayGame($0).orientation }, keepsAwake: !isStuck)
    }

    private func activityChanged() {
        updateScreen()
        if isInBackground { holdSeat() }
    }

    /// What the screen may turn to right now, for `application(_:supportedInterfaceOrientationsFor:)`.
    var supportedOrientations: UIInterfaceOrientationMask { screen.orientations }

    // MARK: Surroundings

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (PlayCenter) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        })
    }

    private func becameActive() {
        isInBackground = false
        letGoOfSeat()
        alerts.clear()
        session?.setAppState(.active)
        session?.reconnectNow()
        island?.appIsInFront()
        Task { await accountChanged() }
    }

    private func enteredBackground() {
        isInBackground = true
        guard let session else { return }
        session.setAppState(.background)
        holdSeat()
    }

    /// Swiped away, maybe by mistake. With voice the app hears about it, and the room waits a
    /// minute for its host.
    private func isClosing() {
        guard let session, let room = session.room, room.isHost else { return }
        alerts.scheduleHostReturn(to: room, of: session.game.id, isClosing: true)
    }

    /// Voice can end, and a room can begin or end, while the app is in the background.
    private func holdSeat() {
        guard let session, session.needsBackgroundTime else { return letGoOfSeat() }
        seat.begin()
        guard let room = session.room, room.isHost, room.id != remindedRoom else { return }
        remindedRoom = room.id
        closesAt = alerts.scheduleHostReturn(to: room, of: session.game.id)
    }

    private func letGoOfSeat() {
        seat.end()
        remindedRoom = nil
        if closesAt != nil { closesAt = nil }
        alerts.cancelHostReturn()
    }

    /// Call it after every sign-in and sign-out. A game belongs to the login that opened it.
    func accountChanged() async {
        guard let session, await session.hasOtherAccount(), self.session === session else { return }
        close()
    }

    /// Downloads a game before it is opened, when that costs the player nothing.
    func prefetch(_ game: Game) {
        // A private build comes from the API with its own rights, and only when it is played.
        // Demo mode has no network at all, and a download does not go through its recordings.
        guard network.allowsPrefetch, !game.isLink, !DemoMode.isActive,
              !removedDownloads.contains(game.sha256) else { return }
        Task(priority: .utility) { [weak self, files] in
            await files.bundles.prefetch(PlayGame(game))
            self?.finishedDownloads += 1
        }
    }

    // MARK: Downloads

    /// Bytes this build takes on the device. Nil when it is not stored.
    func downloadSize(of game: Game) async -> Int? { await files.bundles.size(of: PlayGame(game)) }

    /// - Returns: false when it is still there, because the game runs.
    func removeDownload(of game: Game) async -> Bool {
        guard session?.game.id != game.id else { return false }
        for _ in 0 ..< 3 {
            if await files.bundles.remove(PlayGame(game)) {
                removedDownloads.insert(game.sha256)
                return true
            }
            // A game that was just closed lets go of its files a moment later.
            try? await Task.sleep(for: .milliseconds(400))
        }
        return false
    }
}
