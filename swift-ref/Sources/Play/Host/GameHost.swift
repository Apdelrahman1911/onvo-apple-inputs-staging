import UIKit
import WebKit
import OnvoPlay

/// The web view with the plain game in it, and the only path between the two.
/// It survives minimizing: SwiftUI shows it through `GameHostView`, but does not own it.
///
/// Every page gets a web view of its own. WebKit ends a page for certain only together with its
/// view: a game caught in an endless loop would ignore a navigation, also one to its own successor.
@MainActor
final class GameHost: NSObject {
    /// How much of the game the player has in front of them.
    enum Presence {
        /// On screen, with touches, keys and sound.
        case interactive
        /// Below a sheet, or still starting. It goes on without input.
        case covered
        /// Out of sight in a room. Other players may depend on this page, so it keeps running
        /// without sound.
        case hidden
        /// Out of sight when playing alone. The page sleeps.
        case paused
    }

    private enum Page { case none, loading, connected }

    /// Often enough for a world that others see, and half the work of a game on screen.
    private static let beat = Duration.milliseconds(33)

    var onInput: (() -> Void)?
    /// The page stopped, was replaced, or could not load.
    var onStop: (() -> Void)?
    /// The game has something to show. This comes once per page, some time after it is ready.
    var onShown: (() -> Void)?
    /// Nil while there is no page.
    private(set) var webView: GameWebView?

    var presence: Presence = .covered {
        didSet { if presence != oldValue { presenceChanged() } }
    }

    /// Behind other apps a page gets no frames of its own. Alone, the game sleeps there.
    var isInBackground = false {
        didSet { if isInBackground != oldValue { surroundingsChanged() } }
    }

    /// Others may depend on this page, so the app keeps it going behind other apps, for as long
    /// as the system lets the app itself run: with voice until the player leaves, otherwise for
    /// a moment.
    var isInRoom = false {
        didSet {
            guard isInRoom != oldValue else { return }
            tellRoom()
            surroundingsChanged()
        }
    }

    private let session: GameSession
    /// Set by tests. Otherwise the page decides.
    private let loader: GamePageLoader?
    private let calls = OrderedCalls()
    private let navigation = GameNavigationGuard()
    private var outbox: GameOutbox!
    private var page = Page.none
    private var loading: Task<Void, Never>?
    private var relaying: Task<Void, Never>?
    private var traffic: GameTraffic?
    private var showing: Task<Void, Never>?
    private var beating: Task<Void, Never>?
    private var isSuspended = false
    private var isOverloaded = false
    /// The last window the game was in, to keep a hidden page running there.
    private weak var window: UIWindow?
    private weak var stage: GameStageView?
    private var placing: Task<Void, Never>?

    init(session: GameSession, loader: GamePageLoader? = nil) {
        self.session = session
        self.loader = loader
        super.init()

        navigation.onStop = { [weak self] in self?.pageStopped() }
        outbox = GameOutbox { [weak self] batch in
            // With the `async` variant the call would hold on to the view, and a page that never
            // answers would then live forever. WebKit ends open calls together with the view.
            await withCheckedContinuation { taken in
                guard let webView = self?.webView else { return taken.resume() }
                webView.callAsyncJavaScript("onvoRelay.push(batch)", arguments: ["batch": batch],
                                            in: nil, in: GameScripts.world) { _ in taken.resume() }
            }
        }
        outbox.onOverload = { [weak self] overloaded in
            self?.isOverloaded = overloaded
            self?.updateSuspension()
        }
        relaying = Task { [weak self] in
            for await message in session.page { self?.outbox.add(message) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardDidHide),
                                               name: UIResponder.keyboardDidHideNotification, object: nil)
    }

    // MARK: Page

    /// Replaces the page. The room stays, and the new page gets a fresh view of it.
    func load(_ page: GamePage) {
        unload()
        self.page = .loading
        loading = Task { [weak self] in
            let rules = await GameContentRules.list()
            guard let self, !Task.isCancelled else { return }
            // Without the rules a game does not run at all.
            guard let rules else { return self.pageStopped() }
            self.show(page, rules: rules)
        }
    }

    private func show(_ page: GamePage, rules: WKContentRuleList) {
        let messages = GameMessageHandler()
        messages.onConnect = { [weak self] in self?.pageConnected() }
        messages.onShown = { [weak self] in self?.pageShown() }
        messages.onMessage = { [weak self] text, gesture in self?.receive(text, gesture: gesture) }
        let controller = WKUserContentController()
        controller.addUserScript(GameScripts.page)
        controller.addUserScript(GameScripts.awake)
        controller.addUserScript(GameScripts.start)
        controller.addUserScript(GameScripts.relay)
        if onInput != nil {
            messages.onInput = { [weak self] in self?.onInput?() }
            controller.addUserScript(GameScripts.activity)
        }
        controller.add(rules)
        controller.add(messages, contentWorld: GameScripts.world, name: GameScripts.handler)

        let loader = loader ?? .standard(for: page)
        let configuration = GameWebView.configuration(controller: controller)
        let traffic = GameTraffic()
        loader.prepare(configuration, page, traffic)
        self.traffic = traffic
        let webView = GameWebView(configuration: configuration)
        webView.navigationDelegate = navigation
        webView.uiDelegate = navigation
        webView.scrollView.delegate = navigation
        self.webView = webView
        presenceChanged()
        navigation.expectDocument(at: loader.documentURL)
        loader.load(webView, page)
    }

    /// Ends the page, whatever it is doing.
    func unload() {
        loading?.cancel()
        showing?.cancel()
        beating?.cancel()
        beating = nil
        outbox.close()
        if page == .connected { calls.add { [session] in await session.pageLost() } }
        page = .none
        guard let webView else { return }
        self.webView = nil
        webView.endEditing(true)
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.scrollView.delegate = nil
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        webView.removeFromSuperview()
        // This may run inside of a call from the view itself. It goes when that is over.
        DispatchQueue.main.async { withExtendedLifetime(webView) {} }
    }

    private func pageConnected() {
        guard page == .loading else { return }
        page = .connected
        tellRoom()
        updateBeat()
        outbox.open()
        calls.add { [session] in await session.pageConnected() }
    }

    /// The page looks finished. A game that draws its loading itself still asks for files then.
    private func pageShown() {
        guard page == .connected else { return }
        showing = Task { [weak self, traffic] in
            for _ in 0 ..< 50 where traffic?.isCalm == false {
                guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            }
            if !Task.isCancelled { self?.onShown?() }
        }
    }

    private func pageStopped() {
        guard page != .none else { return }
        unload()
        onStop?()
    }

    private func receive(_ text: String, gesture: Bool) {
        guard page == .connected else { return }
        session.receive(text, gesture: gesture && presence == .interactive)
    }

    // MARK: Presence

    private func presenceChanged() {
        updateSuspension()
        guard let webView else { return }
        // The policy only counts for a web view outside of a window.
        webView.configuration.preferences.inactiveSchedulingPolicy = presence == .paused ? .suspend : .none
        updateSound()
        webView.isUserInteractionEnabled = presence == .interactive
        webView.accessibilityElementsHidden = presence != .interactive
        if presence != .interactive {
            webView.endEditing(true)
            webView.resignFirstResponder()
        }
        placing?.cancel()
        guard presence == .paused else { return place() }
        // The player is still shrinking into the bar. A game that vanished now would show.
        placing = Task { [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            self?.place()
        }
    }

    private func surroundingsChanged() {
        updateSuspension()
        updateSound()
        updateBeat()
    }

    /// A room that goes on behind other apps is not heard there. WebKit itself takes care of a
    /// game that sleeps.
    private func updateSound() {
        let isOut = presence == .hidden || presence == .paused || (isInBackground && isInRoom)
        webView?.setAllMediaPlaybackSuspended(isOut)
    }

    private func updateSuspension() {
        let suspended = presence == .paused || (isInBackground && !isInRoom) || isOverloaded
        guard suspended != isSuspended else { return }
        isSuspended = suspended
        calls.add { [session] in await session.setPageSuspended(suspended) }
    }

    // MARK: Behind other apps

    private func tellRoom() {
        guard page == .connected else { return }
        Task { await tell(isInRoom ? "keep" : "release") }
    }

    private func updateBeat() {
        guard isInBackground, isInRoom, page == .connected else {
            beating?.cancel()
            return beating = nil
        }
        guard beating == nil else { return }
        beating = Task { [weak self] in
            while !Task.isCancelled {
                // The next beat waits for a page that needs longer than one.
                let pause = Task { try? await Task.sleep(for: Self.beat) }
                await self?.tell("beat")
                await pause.value
            }
        }
    }

    private func tell(_ word: String) async {
        await withCheckedContinuation { heard in
            guard let webView else { return heard.resume() }
            webView.callAsyncJavaScript("onvoRelay.tell(word)", arguments: ["word": word],
                                        in: nil, in: GameScripts.world) { _ in heard.resume() }
        }
    }

    // MARK: Place on screen

    func enter(_ stage: GameStageView) {
        self.stage = stage
        window = stage.window
        place()
    }

    func leave(_ stage: GameStageView) {
        guard self.stage === stage else { return }
        self.stage = nil
        // UIKit is still walking through the views it removes.
        placing?.cancel()
        placing = Task { [weak self] in
            if !Task.isCancelled { self?.place() }
        }
    }

    /// WebKit stops a page without a window. That is right for a paused one. A page that
    /// others depend on waits behind the app's own views, where nothing of it shows.
    private func place() {
        guard let webView else { return }
        if presence == .paused {
            webView.removeFromSuperview()
        } else if let stage {
            if webView.superview !== stage {
                stage.addSubview(webView)
                webView.frame = stage.bounds
            }
            // Keys and controllers go to the first responder, which has to be in a window.
            if presence == .interactive { webView.becomeFirstResponder() }
        } else if presence == .hidden, let window {
            window.insertSubview(webView, at: 0)
        } else {
            webView.removeFromSuperview()
        }
    }

    /// WebKit moves the page up for a text field and sometimes leaves it there.
    @objc private func keyboardDidHide() {
        guard let scroll = webView?.scrollView else { return }
        let lowest = max(0, scroll.contentSize.height - scroll.bounds.height)
        if scroll.contentOffset.y > lowest { scroll.setContentOffset(CGPoint(x: 0, y: lowest), animated: false) }
    }

    // MARK: End

    /// Ends the page and lets go of everything. A host is not used again after this.
    func tearDown() {
        onInput = nil
        onStop = nil
        onShown = nil
        unload()
        relaying?.cancel()
        placing?.cancel()
    }
}
