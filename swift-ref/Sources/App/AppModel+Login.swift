import Foundation

/// A sign-out ended the login on this device, and the server could not be told.
enum UnheardSignOut: Equatable {
    case device, everywhere
}

/// How logins begin and end. Everything that ends one goes through `closeLogin`.
extension AppModel {
    // MARK: Signing in

    /// Takes over a login that a sign-in screen received.
    func signIn(with pair: TokenPair) async {
        let account = AccessTokenClaims(pair.accessToken)?.sub
        if isMember {
            if await authenticator.account == account { return await renewLogin(pair) }
            await closeLogin(next: .guest, erasesWork: true)
        }
        // Has to be done before the new account can open any of it.
        if leftWork.mustGo(for: account) {
            unsent = UnsentReplies()
            await UnsentWork.erase()
        }
        let login = await authenticator.applyUserSession(pair)
        leftWork.owner = nil
        let loaded = try? await api.auth.status()
        guard await authenticator.credentials().epoch == login else { return }
        show(loaded)
        await beginSession()
        UserDefaults.standard.removeObject(forKey: Self.guestKey)
        ended = nil
        phase = .signedIn
        // A guest's game must not go on under the new account.
        await play.accountChanged()
        router.signedIn()
        await memberArrived()
    }

    /// The same person with a new password. Their screens stay as they are.
    private func renewLogin(_ pair: TokenPair) async {
        await authenticator.applyUserSession(pair)
        AgentClipboard.clear()
        session.settings.renewAgents()
        session.live.stop()
        session.live.start()
        await refreshStatus()
        await registerDevice()
    }

    func beginSession() async {
        let account = await authenticator.account ?? status?.user.id
        session.end()
        session = MemberSession(api: api, account: account, unsent: unsent)
        session.live.start()
        followCounts()
    }

    func memberArrived() async {
        await PushPermission.registerIfGranted()
        await registerDevice()
        await session.membership.start(for: self)
    }

    /// Puts this device on the list in the settings. With a token it also gets pushes. The token can
    /// arrive before the login or long after it, so this runs for both.
    func registerDevice() async {
        guard isMember else { return }
        try? await api.devices.register(info: .current(), pushToken: PushTokens.fcm)
    }

    // MARK: Leaving

    /// The person signs out. It always works on this device. When the server can not be told, the
    /// app says what that means.
    func signOut(everywhere: Bool = false) async {
        guard isMember, !isLeaving else { return }
        isLeaving = true
        defer { isLeaving = false }
        play.close()
        visit.end()
        AgentClipboard.clear()
        let isHeard = await authenticator.tellSignOut(everywhere: everywhere)
        await closeLogin(next: .signedOut, erasesWork: true)
        if !isHeard { unheardSignOut = everywhere ? .everywhere : .device }
    }

    /// The account was just deleted or deactivated, and all its logins with it.
    func accountClosed() async {
        guard isMember, !isLeaving else { return }
        isLeaving = true
        defer { isLeaving = false }
        await closeLogin(next: .guest, erasesWork: true)
    }

    /// A new password ended every login, this one too, and signing in again did not work.
    func passwordChanged() async {
        leftWork.owner = await authenticator.account
        await loginEnded(.expired)
    }

    /// The server ended the login. The person did not ask for it, so the app stays open for them as
    /// a guest and keeps what they had not sent yet.
    func loginEnded(_ ending: LoginEnding) async {
        guard phase == .signedIn || phase == .launching, !isLeaving else { return }
        await closeLogin(next: .guest, erasesWork: false)
        ended = ending
    }

    private func closeLogin(next: Phase, erasesWork: Bool) async {
        // First of all nothing goes out any more, also nothing that waits for its turn.
        visit.end()
        AgentClipboard.clear()
        play.close()
        // A link that opened the app is not about the login that turned out to be over.
        if phase != .launching { router.reset() }
        await authenticator.clearUserSession()
        if erasesWork { leftWork.owner = nil }

        counting?.cancel()
        session.end()
        visit = Visit(authenticator)
        if erasesWork { unsent = UnsentReplies() }
        session = MemberSession(api: api, account: nil, unsent: unsent)
        show(nil)
        ended = nil
        RecentSearches.erase()
        ImagePipeline.shared.forgetAll()
        PushPermission.stop()
        if next == .guest { UserDefaults.standard.set(true, forKey: Self.guestKey) }
        phase = next
        if erasesWork { await UnsentWork.erase() }
    }
}
