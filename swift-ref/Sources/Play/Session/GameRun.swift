import Foundation
import Observation
import OnvoPlay

/// The game itself: getting it onto the device, starting its page, bringing the page back,
/// and telling it what the player sees and hears. It knows nothing about rooms, except that
/// a page in a room has to keep running.
@MainActor @Observable
final class GameRun {
    /// What the system says about the app.
    enum AppState { case active, inactive, background }

    /// Time in front of the player that a page may take to start.
    private static let startLimit = 30
    /// How long a game that runs may go on loading behind the app's own picture.
    private static let showLimit = 20

    /// A restart for a new release replaces the card.
    private(set) var game: Game
    private(set) var phase: PlaySession.Phase = .preparing(progress: nil)
    private(set) var host: GameHost?
    /// The page listens and answers. The player may still see the app's own picture above it.
    private(set) var isReady = false
    private(set) var hasAccount = false
    private(set) var hasLook = false
    private(set) var graphics: [GraphicsOption] = []

    let isPreview: Bool
    /// Room and interface events. `ready` arrives after the game was set up.
    @ObservationIgnored var onEvent: (SessionEvent) -> Void = { _ in }
    /// The phase or what the player sees of the game changed.
    @ObservationIgnored var onChange: () -> Void = {}
    /// The game runs from this device because there is no connection.
    @ObservationIgnored var onOffline: () -> Void = {}

    // What the page is told
    @ObservationIgnored var settings: PlaySettings { didSet { sendSettings() } }
    @ObservationIgnored var viewport: GameViewport? { didSet { sendViewport() } }
    @ObservationIgnored var names = SeatNames() { didSet { if names != oldValue { sendNames() } } }
    @ObservationIgnored var isPresented = true { didSet { visibilityChanged() } }
    @ObservationIgnored var appState = AppState.active { didSet { visibilityChanged() } }
    /// Something of the player lies above the game.
    @ObservationIgnored var isCovered = false { didSet { updatePresence() } }
    /// The room of the game was closed. The page sleeps below the message about it, instead of going on alone.
    @ObservationIgnored var isRoomOver = false { didSet { if isRoomOver != oldValue { updatePresence() } } }
    @ObservationIgnored var isInRoom = false { didSet { if isInRoom != oldValue { updatePresence() } } }

    @ObservationIgnored private(set) var engine: PlayEngine?
    /// The sign-in that opened the game, once it was looked up.
    @ObservationIgnored private var sessionID: String?
    /// Nil for guests.
    @ObservationIgnored private(set) var accountID: String?
    @ObservationIgnored private var isIdentified = false
    @ObservationIgnored private var activity: PlayActivity?
    // Switching back to a game in the same room resumes that play.
    @ObservationIgnored private var plays: [String: PlayActivity] = [:]
    @ObservationIgnored private let launcher: PlayLauncher
    @ObservationIgnored private let account: any PlayAccount
    @ObservationIgnored private let files: PlayFiles
    @ObservationIgnored private let time: PlayTime

    /// The page has something to show.
    @ObservationIgnored private var isShown = false
    /// The page ended while nobody saw it. It comes back with the player.
    @ObservationIgnored private var needsPage = false
    /// A download may still report how far it is.
    @ObservationIgnored private var isDownloading = false
    /// A hidden page that others depend on is brought back once, not in a loop.
    @ObservationIgnored private var hasRevivedHidden = false
    @ObservationIgnored private var sentFocus: Bool?
    @ObservationIgnored private var sentSound: Bool?
    @ObservationIgnored private var launching: Task<Void, Never>?
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var listening: Task<Void, Never>?

    init(game: Game, isPreview: Bool, settings: PlaySettings, api: OnvoAPI, account: any PlayAccount,
         files: PlayFiles, time: PlayTime) {
        self.game = game
        self.isPreview = isPreview
        self.settings = settings
        self.account = account
        self.files = files
        self.time = time
        launcher = PlayLauncher(api: api, bundles: files.bundles, isPreview: isPreview)
    }

    func current() throws -> PlayEngine {
        guard let engine else { throw PlayError("unavailable") }
        return engine
    }

    /// Whether the game is in front of the player and nothing lies above it.
    var isInteractive: Bool { host?.presence == .interactive }

    /// True when another account is signed in than the one that opened the game.
    func hasOtherAccount() async -> Bool {
        // A game that never got as far as an engine asks again when it is tried again.
        if case .failed = phase, engine == nil { return false }
        guard isIdentified else { return false }
        return await account.sessionID() != sessionID
    }

    // MARK: Start

    private func observe(_ release: Game, room: Bool) {
        guard OnvoConfig.activityV2, !isPreview, !Task.isCancelled else { return }
        let key = "\(release.id):\(release.version)"
        if let prior = plays[key] {
            activity = prior
        } else {
            let play = PlayActivity(client: launcher.api.client, game: release.id, version: release.version,
                                    login: sessionID, room: room)
            activity = play
            plays[key] = play
            play.attempt()
        }
        activity?.presence(interactive: false, room: isInRoom)
    }

    /// - Parameters:
    ///   - card: another game than the one before. Nil starts the same again.
    ///   - needsCurrent: only the build that is live now will do.
    ///   - fromRoom: the entry point is a room invitation or room creation.
    func launch(_ card: Game? = nil, needsCurrent: Bool, fromRoom: Bool = false) {
        if let card { game = card }
        prepare { [launcher, account, game] run in
            let sessionID = await account.sessionID()
            let accountID = await account.accountID()
            run.sessionID = sessionID
            run.isIdentified = true
            run.hasAccount = sessionID != nil
            try Task.checkCancellation()
            run.observe(game, room: fromRoom)
            let launch = try await launcher.launch(game, needsCurrent: needsCurrent, isSignedIn: sessionID != nil,
                willLoad: { [weak run] release in
                    // A stored card may point to a superseded release.
                    if release.version != game.version {
                        run?.activity?.finish()
                        run?.observe(release, room: fromRoom)
                    }
                }, progress: run.progress())
            try Task.checkCancellation()
            run.accountID = accountID
            let host = try run.setUp(launch.game).host
            if launch.isOffline { run.onOffline() }
            run.show(launch.page, in: host)
        }
    }

    /// The room went on with another game. The old page goes at once, and the seat moves before the new
    /// game is on the device: people, chat and voice go on while it loads.
    func follow() {
        guard let old = engine?.session else { return }
        end(switching: true)
        prepare { [launcher] run in
            let move: RoomMove
            do {
                move = try await old.followRoom()
            } catch let refusal as PlayError where refusal != .cancelled {
                throw refusal.status == 401 ? PlayFailure.signIn : .leftBehind
            }
            let card: Game, host: GameHost
            do {
                card = try await launcher.card(of: move)
                try Task.checkCancellation()
                run.observe(card, room: true)
                let new = try run.setUp(card)
                host = new.host
                guard await new.engine.session.take(move.link) else { throw PlayFailure.leftBehind }
            } catch {
                // Others should not have to wait for a seat that nobody uses.
                Task { await move.link.leave() }
                let failure = PlayFailure(error)
                throw [.region, .signIn].contains(failure) ? failure : PlayFailure.leftBehind
            }
            let page = try await launcher.page(of: card, progress: run.progress())
            try Task.checkCancellation()
            run.show(page, in: host)
        }
    }

    /// Replaces only the page, from the stored copy. The room goes on.
    func reloadPage() {
        guard let host else { return launch(needsCurrent: false) }
        needsPage = false
        if activity == nil { observe(game, room: isInRoom) }
        prepare { [launcher, game] run in
            let page = try await launcher.page(of: game)
            try Task.checkCancellation()
            run.show(page, in: host)
        }
    }

    private func prepare(_ work: @escaping @MainActor (GameRun) async throws -> Void) {
        starting?.cancel()
        isDownloading = false
        forgetPage()
        setPhase(.preparing(progress: nil))
        launching?.cancel()
        launching = Task {
            do {
                try await work(self)
            } catch {
                if !Task.isCancelled { fail(PlayFailure(error)) }
            }
        }
    }

    private func progress() -> @Sendable (Double) -> Void {
        isDownloading = true
        return { [weak self] fraction in Task { @MainActor in self?.downloaded(fraction) } }
    }

    private func downloaded(_ fraction: Double) {
        // Reports from other threads can arrive late or out of order.
        guard case .preparing(let known) = phase, isDownloading, fraction > known ?? 0 else { return }
        phase = .preparing(progress: fraction)
    }

    /// The engine of a game, and the place for its page.
    private func setUp(_ card: Game) throws -> (engine: PlayEngine, host: GameHost) {
        game = card
        let engine = try PlayEngine(game: PlayGame(card, isPreview: isPreview), api: launcher.api.client.baseURL,
                                    account: account, sessionID: sessionID, accountID: accountID, files: files)
        self.engine = engine
        listening = Task { [weak self] in
            for await event in engine.session.events {
                guard let self, self.engine === engine else { return }
                self.receive(event)
            }
        }
        let host = GameHost(session: engine.session)
        if OnvoConfig.activityV2 && !isPreview { host.onInput = { [weak self] in self?.activity?.input() } }
        host.onStop = { [weak self] in self?.pageStopped() }
        host.onShown = { [weak self] in self?.pageShown() }
        self.host = host
        sendViewport()
        sendNames()
        return (engine, host)
    }

    private func show(_ page: GamePage, in host: GameHost) {
        isDownloading = false
        forgetPage()
        setPhase(.preparing(progress: nil))
        host.load(page)
        wait(Self.startLimit) { $0.fail(.startFailed, timedOut: true) }
    }

    private func wait(_ limit: Int, then act: @escaping @MainActor (GameRun) -> Void) {
        starting?.cancel()
        starting = Task { [weak self, time] in
            var seconds = 0
            while seconds < limit {
                guard (try? await time.sleep(.seconds(1))) != nil, !Task.isCancelled else { return }
                // The system stops pages of an app in the background. That is not the game's fault.
                if self?.appState == .active { seconds += 1 }
            }
            if let self { act(self) }
        }
    }

    private func forgetPage() {
        isReady = false
        isShown = false
    }

    private func receive(_ event: SessionEvent) {
        switch event {
        case .ready(let hasLook, let names): started(hasLook: hasLook, graphics: GraphicsOption.offered(names))
        case .failed: return fail(.startFailed)
        default: break
        }
        onEvent(event)
    }

    private func started(hasLook: Bool, graphics: [GraphicsOption]) {
        self.hasLook = hasLook
        self.graphics = graphics
        // A new page knows nothing yet.
        sentFocus = nil
        sentSound = nil
        isReady = true
        activity?.ready()
        sendSettings()
        // The game may still have a lot to load, and a loading screen of its own for it.
        if isShown { return reveal() }
        wait(Self.showLimit) { $0.reveal() }
    }

    private func pageShown() {
        isShown = true
        if isReady { reveal() }
    }

    private func reveal() {
        starting?.cancel()
        guard isReady, phase != .running else { return }
        setPhase(.running)
    }

    // MARK: End of a page

    /// The page goes with it. It could still be busy, or play on below the message.
    private func fail(_ failure: PlayFailure, timedOut: Bool = false) {
        let reason: PlayActivity.Failure = switch failure {
        case .offline, .service: .network
        case .stopped, .startFailed: timedOut ? .timeout : .runtime
        case .storageFull: .archive
        default: .unknown
        }
        activity?.finish(failure: reason)
        plays.removeValue(forKey: "\(game.id):\(game.version)")
        activity = nil
        starting?.cancel()
        host?.unload()
        forgetPage()
        setPhase(.failed(failure))
    }

    private func pageStopped() {
        if isPresented, appState == .active { return fail(phase == .running ? .stopped : .startFailed) }
        // Memory got tight while the player was elsewhere. That is no failure to talk about.
        starting?.cancel()
        forgetPage()
        needsPage = true
        setPhase(.preparing(progress: nil))
        bringPageBack()
    }

    /// At once for a player who sees it. Out of sight only for a room, whose world may live in it.
    private func bringPageBack() {
        guard needsPage else { return }
        if !isPresented || appState == .background {
            guard isInRoom, !hasRevivedHidden else { return }
            hasRevivedHidden = true
        }
        reloadPage()
    }

    /// Ends the page and the engine, and with it a room.
    /// - Returns: when the service knows that the seat is free.
    @discardableResult
    func end(switching: Bool = false) -> Task<Void, Never> {
        if switching {
            activity?.presence(interactive: false, room: true)
        } else {
            for play in plays.values { play.finish() }
            plays.removeAll()
        }
        activity = nil
        launching?.cancel()
        starting?.cancel()
        listening?.cancel()
        host?.tearDown()
        host = nil
        forgetPage()
        needsPage = false
        let ended = engine
        engine = nil
        return Task { await ended?.session.close() }
    }

    // MARK: What the page is told

    private func setPhase(_ new: PlaySession.Phase) {
        phase = new
        updatePresence()
    }

    private func visibilityChanged() {
        if isPresented, appState == .active { hasRevivedHidden = false }
        updatePresence()
        bringPageBack()
    }

    private func updatePresence() {
        host?.presence = presence
        activity?.presence(interactive: isInteractive, room: isInRoom)
        host?.isInRoom = isInRoom
        host?.isInBackground = appState == .background
        sendFocus()
        sendSound()
        onChange()
    }

    private var presence: GameHost.Presence {
        if isRoomOver, phase == .running { return .paused }
        if isPresented { return phase == .running && !isCovered && appState == .active ? .interactive : .covered }
        // A page that still starts is not put to sleep half way.
        return isInRoom || phase != .running ? .hidden : .paused
    }

    /// Like in the browser player, a game hears of each change once.
    private func sendFocus() {
        guard phase == .running, let engine, isInteractive != sentFocus else { return }
        let focus = isInteractive
        sentFocus = focus
        engine.calls.add { [session = engine.session] in await session.setFocus(focus) }
    }

    private func sendSound() {
        let isAway = isInRoom && appState == .background
        let sound = settings.sound && isPresented && !isAway
        guard isReady, let engine, sound != sentSound else { return }
        sentSound = sound
        engine.calls.add { [session = engine.session] in await session.setSound(sound) }
    }

    private func sendViewport() {
        guard let engine, let viewport else { return }
        engine.calls.add { [session = engine.session] in await session.setViewport(viewport) }
    }

    private func sendNames() {
        guard let engine else { return }
        engine.calls.add { [session = engine.session, names] in await session.setNames(names) }
    }

    private func sendSettings() {
        sendSound()
        guard isReady, let engine else { return }
        let session = engine.session
        if hasLook {
            let x: Double = settings.lookX < 0 ? -1 : 1
            let y: Double = settings.lookY < 0 ? -1 : 1
            engine.calls.add { await session.setLook(x: x, y: y) }
        }
        guard !graphics.isEmpty else { return }
        let values = Dictionary(uniqueKeysWithValues: graphics.map { ($0.rawValue, $0.value(in: settings)) })
        engine.calls.add { await session.setGraphics(values) }
    }
}
