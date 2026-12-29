import Foundation
import Observation

/// The app's composition root: it knows who is here and owns what lives as long as the app does.
/// Signing in and out is in `AppModel+Login`, the numbers of the badges in `AppModel+Counts`.
@MainActor @Observable
final class AppModel {
    /// The one of the running app. A button on a notification needs it too, also when no screen was ever there.
    static let shared = AppModel()

    enum Phase: Equatable {
        case launching
        /// The sign-in screen.
        case signedOut
        /// Looks around without an account.
        case guest
        case signedIn
    }

    let settings = AppSettings()
    let toasts = ToastCenter.shared
    let router = AppRouter()
    /// The running game, its room and its voice.
    let play: PlayCenter
    @ObservationIgnored let authenticator: Authenticator
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored let leftWork = LeftWork()

    // The files of this class change these, and nobody else.
    var phase: Phase = .launching
    var visit: Visit
    /// What this login shares between screens. A new one for every account.
    var session: MemberSession
    var status: Status?
    /// The server ended the last login. The shell explains it until the person has read it.
    var ended: LoginEnding?
    /// A sign-out that the server may not know about.
    var unheardSignOut: UnheardSignOut?
    /// The server refuses everything for the place somebody is in.
    var isRegionBlocked = false
    private(set) var relationshipRevision = 0
    /// A chosen sign-out waits for the server. Nothing can be tapped meanwhile.
    var isLeaving = false
    /// Goes from one session to the next, but never to another account.
    @ObservationIgnored var unsent = UnsentReplies()
    @ObservationIgnored var countsClock = CountsClock()
    @ObservationIgnored var counting: Task<Void, Never>?
    /// A tapped push that waits until it is known who is signed in.
    @ObservationIgnored private var waitingPush: PushLink?
    @ObservationIgnored private var start: Task<Void, Never>?

    /// Signs with the login of this visit. Ask for it when it is needed instead of keeping it.
    var api: OnvoAPI { visit.api }
    var isMember: Bool { phase == .signedIn }

    init(client: APIClient = .shared, store: TokenStore = TokenStore()) {
        self.client = client
        let authenticator = Authenticator(store: store, client: client)
        self.authenticator = authenticator
        // The player outlives logins and closes a game whose account changed by itself.
        play = PlayCenter(api: OnvoAPI(client: client), identity: DemoPlay.account ?? MemberIdentity(authenticator: authenticator))
        let visit = Visit(authenticator)
        self.visit = visit
        session = MemberSession(api: visit.api, account: nil, unsent: unsent)
    }

    func relationshipsChanged() { relationshipRevision += 1 }

    // MARK: Start

    /// Finds out who is here and what the app opens with. Only the first call does something, and all of them wait for it.
    func bootstrap() async {
        if start == nil { start = Task { await firstStart() } }
        await start?.value
    }

    private func firstStart() async {
        await client.setTokenProvider(authenticator)
        await authenticator.setHandlers(
            ended: { [weak self] in await self?.loginEnded($0) },
            region: { [weak self] in await self?.regionRefused() }
        )
        L.shared.locale = settings.locale
        SharedStore.language = settings.locale
        PushButtons.register()
        if DemoMode.isActive { return await startDemo() }

        if await authenticator.hasStoredSession {
            await startAsMember()
        } else {
            // A tapped link has to lead somewhere, also on a phone without an account.
            phase = router.hasWaitingLink || UserDefaults.standard.bool(forKey: Self.guestKey) ? .guest : .signedOut
            await session.membership.start(for: self)
        }
        waitingPush = nil
        // Guests can ask questions and see stories with it.
        try? await authenticator.ensureAnonToken()
    }

    /// Without a network the login is still good, and saved pages still open. Only a refused one
    /// ends it, and the authenticator reports that by itself.
    private func startAsMember() async {
        let kept = await api.auth.lastStatus()
        let known = if let kept { kept } else { try? await api.auth.status() }
        guard phase == .launching else { return }
        show(known)
        await beginSession()
        guard phase == .launching else { return }
        phase = .signedIn
        if let push = waitingPush { receive(push) }
        if kept != nil { await refreshStatus() }
        await memberArrived()
    }

    /// Recorded answers instead of a session. The rest of the app does not know about it.
    private func startDemo() async {
        switch DemoMode.user {
        case .signedOut:
            phase = .signedOut
            return
        case .ended:
            ended = .expired
            phase = .guest
        case .guest:
            phase = .guest
        case .member:
            show(try? await api.auth.status())
            await beginSession()
            phase = .signedIn
            Task { await session.membership.start(for: self) }
        }
        if let link = DemoMode.link.flatMap({ AppLink($0, site: OnvoConfig.webBaseURL) }) { receive(link) }
        #if DEBUG
        if DemoMode.sendsPushes { Task { await DemoPushes.send(in: self) } }
        await DemoLaunch.show(in: self)
        #endif
    }

    // MARK: Guests

    static let guestKey = "onvo_guest"

    /// Games, rooms and public profiles are open to everybody.
    func lookAround() {
        guard phase == .signedOut else { return }
        UserDefaults.standard.set(true, forKey: Self.guestKey)
        phase = .guest
    }

    // MARK: What comes from outside

    func receive(_ link: AppLink) {
        router.receive(link)
        if phase == .signedOut { phase = .guest }
    }

    /// A game file from the Files app or a share sheet.
    func receive(file url: URL) {
        router.importFile = url
        receive(.build)
    }

    /// A push was sent to one account. Another account on this device must not open it.
    func receive(_ push: PushLink) {
        switch phase {
        case .launching: waitingPush = push
        case .signedOut, .guest: break
        case .signedIn:
            Task {
                // Known from the login itself, also when nothing could be loaded yet.
                let own = await authenticator.account
                guard isMember, push.recipient == nil || push.recipient == own else { return }
                if let place = push.place, ChatPresence.current != place.chat {
                    session.outbox.open(place.chat, at: place.message)
                }
                router.receive(push.link)
            }
        }
    }

    /// A push arrived while the app is open. What it says about the numbers is old by then.
    /// - Returns: false when the person already looks at what it is about.
    func shouldShow(_ payload: [AnyHashable: Any]) -> Bool {
        // The server may still send to an account that left this device while it was offline.
        if let recipient = PushLink(payload).recipient, phase != .launching {
            guard isMember, status.map({ $0.user.id == recipient }) ?? true else { return false }
        }
        if !session.live.isConnected { Task { await refreshStatus() } }
        let isCovered = play.stage == .fullScreen || router.sheet != nil || router.story != nil
        return isCovered || !ChatPresence.isShowing(payload)
    }

    // MARK: Region

    private func regionRefused() {
        guard !isRegionBlocked else { return }
        play.close()
        isRegionBlocked = true
    }

    /// Any answer that is not this refusal opens the app again.
    /// - Returns: why it stays closed.
    @discardableResult
    func checkRegion() async -> APIError? {
        do {
            try await api.client.send(.get("games", query: ["limit": "1"], auth: .none))
        } catch let error as APIError where error.httpStatus != 0 && error.httpStatus != 451 {
            // The app was let in, whatever else went wrong.
        } catch {
            return error as? APIError ?? .transport(error)
        }
        isRegionBlocked = false
        await refreshStatus()
        return nil
    }

    // MARK: Coming and going

    /// The app came back to the front.
    func returned() async {
        if isRegionBlocked { await checkRegion() }
        guard isMember else { return await session.membership.start(for: self) }
        session.live.start()
        await refreshStatus()
        // The permission may have been given in the system's settings.
        await PushPermission.registerIfGranted()
        await session.membership.start(for: self)
    }

    /// The phone has a network again. Without this the live connection waits for its next attempt,
    /// and the badges with it.
    func networkReturned() async {
        guard isMember, !isRegionBlocked else { return }
        session.live.retryNow()
        await refreshStatus()
    }

    /// Nobody looks at the screens now. Pushes tell about news, and a running room keeps its own connection.
    func left() { session.live.stop() }
}
