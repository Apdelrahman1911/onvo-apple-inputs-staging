import SwiftUI
import UIKit
import StoreKit
import Observation

/// The app's composition root and session state. Wires the `APIClient` to the
/// `Authenticator`, tracks the auth phase that `RootView` switches on, and holds
/// the current-user `Status` (identity + unread badges) for the shell.
@MainActor @Observable
final class AppModel {
    enum Phase: Equatable { case launching, signedOut, signedIn }

    let settings = AppSettings()
    let toasts = ToastCenter.shared
    let api: OnvoAPI
    private let authenticator: Authenticator

    private(set) var phase: Phase = .launching
    private(set) var status: Status?
    private(set) var relationshipRevision = 0

    func relationshipsChanged() {
        ThreadCache.shared.clear()
        relationshipRevision += 1
    }

    init() {
        let client = APIClient.shared
        self.authenticator = Authenticator(client: client)
        self.api = OnvoAPI(client: client)
    }

    /// One-time startup: wire token provider, restore session, mint guest token.
    func bootstrap() async {
        APIClientHolder.shared = api          // let StoreKitManager reach the API
        await api.client.setTokenProvider(authenticator)
        await authenticator.setAuthFailureHandler { [weak self] in
            await self?.signOutLocally()
        }
        L.shared.locale = settings.locale

        // Screenshot/demo mode: skip auth entirely and boot into the signed-in
        // shell with canned status (fixtures answer every request).
        if DemoMode.isActive {
            status = try? await api.auth.status()
            phase = .signedIn
            return
        }

        if await authenticator.hasStoredSession {
            do {
                status = try await api.auth.status()
                phase = .signedIn
                await registerDevice()
            } catch {
                phase = .signedOut
            }
        } else {
            phase = .signedOut
        }
        // Best-effort guest session so logged-out visitors can act anonymously.
        _ = try? await authenticator.ensureAnonToken()
    }

    // MARK: Auth actions

    func login(identifier: String, password: String) async throws {
        let pair = try await api.auth.login(identifier: identifier, password: password)
        await applySession(pair)
    }

    func register(username: String, email: String, password: String, displayName: String?) async throws {
        let pair = try await api.auth.register(username: username, email: email, password: password, displayName: displayName)
        await applySession(pair)
    }

    func completeOAuth(_ pair: TokenPair) async {
        await applySession(pair)
    }

    func signInWithApple(identityToken: String, firstName: String?, lastName: String?, email: String?) async throws {
        let pair = try await api.auth.apple(identityToken: identityToken, firstName: firstName, lastName: lastName, email: email)
        await applySession(pair)
    }

    /// The API handles the provider code exchange. Accept its one-time token
    /// only on the callback issued for this sign-in attempt.
    func signInWithProvider(_ provider: String) async throws {
        let attempt = OAuthAttempt(provider: provider)
        let url = try await api.auth.oauthURL(provider, returnUrl: attempt.returnURL)
        let callback = try await OAuthWebSession.start(url: url, scheme: "onvo")
        let ott = try attempt.token(from: callback)
        let pair = try await api.auth.exchangeOtt(ott)
        await applySession(pair)
    }

    func requestPasswordReset(identifier: String) async throws { try await api.auth.requestReset(identifier: identifier) }
    func submitPasswordReset(identifier: String, code: String, newPassword: String) async throws {
        try await api.auth.submitReset(identifier: identifier, code: code, newPassword: newPassword)
    }
    func resendVerificationEmail() async throws { try await api.auth.resendVerificationEmail() }

    func logout(allDevices: Bool = false) async {
        _ = try? await api.auth.logout(allDevices: allDevices)
        await authenticator.clearUserSession()
        signOutLocally()
    }

    func refreshStatus() async {
        status = try? await api.auth.status()
    }

    /// Self-heal Apple Plus: if StoreKit says this device has an active onvo Plus
    /// entitlement but the server hasn't reflected it (a purchase whose link POST
    /// failed, or a renewal whose webhook never arrived), re-hand the *verified*
    /// signed transaction to the backend — which validates it against Apple's
    /// certs and activates idempotently — then pull the authoritative status.
    /// Runs at launch and on every foreground, so a stuck purchase can never stay
    /// stuck for more than one app open. Reads `Transaction.currentEntitlements`
    /// directly (no StoreKitManager instance — avoids spinning a second updates
    /// listener).
    func reconcileAppleEntitlement() async {
        // Screenshot/demo: never touch StoreKit (avoids a system billing alert).
        guard phase == .signedIn, !DemoMode.isActive else { return }
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result,
                  StoreKitManager.productIDs.contains(t.productID),
                  t.revocationDate == nil else { continue }
            do {
                try await api.subscriptions.apple(signedTransaction: result.jwsRepresentation)
                await t.finish()
                await refreshStatus()
            } catch {
                // Leave the transaction available for the next reconciliation.
            }
            return
        }
    }

    /// Optimistically clear the Notifications tab badge the moment the tab opens
    /// (the server marks them `seen` when the list is fetched; this avoids a lag
    /// before the next status refresh). The Inbox badge is left untouched — it
    /// reflects real pending inbox items, not a transient "opened" state.
    func markNotificationsSeen() {
        status?.counts.unreadNotifications = 0
    }

    func updateRequestCount(_ count: Int) {
        status?.counts.pendingFollowRequests = count
    }

    /// Optimistically drop the Inbox tab badge by one the moment a pending
    /// question is answered (before the next status refresh catches up), so the
    /// count reflects reality immediately. Decrements both the pending-inbox
    /// count and the unseen-messages fallback the badge reads from.
    func markInboxAnswered() {
        // Mutate a local copy and write back ONCE. Writing `status?.x = f(status?.x)`
        // directly overlaps the assignment's `modify` access to `status` with the
        // read in the right-hand getter — a Swift exclusive-access violation that
        // traps in Debug builds (release elides the check). See crash in
        // markInboxAnswered via AnswerComposer.publish.
        guard var s = status else { return }
        s.counts.pendingInbox = s.counts.pendingInbox.map { max(0, $0 - 1) }   // Int? — leave nil as nil
        s.counts.unreadMessages = max(0, s.counts.unreadMessages - 1)          // Int
        status = s
    }

    private func applySession(_ pair: TokenPair) async {
        await authenticator.applyUserSession(pair)
        status = try? await api.auth.status()
        phase = .signedIn
        await registerDevice()
    }

    /// Register this device so it appears in Settings → Devices & sessions, and —
    /// once the push permission flow has yielded one — carry the FCM token so the
    /// backend can deliver pushes to this session. Re-runs on every sign-in, so a
    /// token captured before auth still lands.
    func registerDevice() async {
        try? await api.devices.register(info: .current(), pushToken: PushTokens.fcm)
    }

    private func signOutLocally() {
        status = nil
        phase = .signedOut
        // Drop all cached responses so no data survives a sign-out / auth failure.
        ThreadCache.shared.clear()
        Task { await ResponseCache.shared.clearAll() }
    }
}
