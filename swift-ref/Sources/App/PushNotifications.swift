import UIKit
import UserNotifications
import Observation
// System framework, guaranteed at the iOS 17 deployment target — imported
// unconditionally (NOT behind `#if canImport`, which silently stripped the ATT
// call in one build environment and shipped a no-prompt binary). Linked
// explicitly via `sdk: AppTrackingTransparency.framework` in project.yml.
import AppTrackingTransparency
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

/// Latest FCM registration token. Held statically so device registration can
/// carry it even when the token arrives before sign-in (we re-register on every
/// sign-in via `AppModel.registerDevice`).
enum PushTokens {
    @MainActor static var fcm: String?
}

/// A parsed push payload. FCM delivers the backend's `data` block as flat
/// strings in `userInfo` (`type`, `target_id`, `actor_id`, and — for messages —
/// `kind` + `actor_username`). `AppShell` reads this to deep-link the tap.
struct PushPayload: Equatable {
    let type: String
    let targetId: String?
    let recipientId: String?
    let messageId: String?
    let actorId: String?
    let kind: String?            // message pushes: "dm" vs question (nil)
    let actorUsername: String?   // message pushes: sender's username (DM thread title)
}

/// Holds the last tapped push so `AppShell` can route it. The app uses per-tab
/// `NavigationStack`s; `AppShell` switches tab AND pushes a `Route` onto that
/// tab's path (or presents the story viewer) — see `AppShell.consumePending()`.
@MainActor @Observable
final class PushRouter {
    static let shared = PushRouter()
    /// Set on tap (warm or cold launch) and consumed+cleared by `AppShell`.
    var pending: PushPayload?

    func handle(_ userInfo: [AnyHashable: Any]) {
        func str(_ key: String) -> String? {
            guard let v = userInfo[key] as? String, !v.isEmpty else { return nil }
            return v
        }
        pending = PushPayload(
            type: str("type") ?? "",
            targetId: str("post_id") ?? str("target_id"),
            recipientId: str("recipient_id"),
            messageId: str("message_id"),
            actorId: str("actor_id"),
            kind: str("kind"),
            actorUsername: str("actor_username")
        )
    }
}

/// Wires push notifications: requests permission, registers with APNs, and — when
/// the Firebase Messaging SDK is present — exchanges the APNs token for an FCM
/// token and ships it to the backend. All Firebase code is gated behind
/// `#if canImport(FirebaseMessaging)` so the app builds with or without the
/// package; add the SPM package + `GoogleService-Info.plist` to activate (see
/// project.yml).
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        #if canImport(FirebaseCore)
        // Configure only when the plist actually resolves, so a build/checkout
        // without GoogleService-Info.plist launches cleanly instead of crashing.
        if FirebaseApp.app() == nil,
           let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let options = FirebaseOptions(contentsOfFile: path) {
            FirebaseApp.configure(options: options)
        }
        #endif
        UNUserNotificationCenter.current().delegate = self
        #if canImport(FirebaseMessaging)
        Messaging.messaging().delegate = self
        #endif
        requestPushAuthorization()
        return true
    }

    /// Ask once for notification permission, then register with APNs on grant.
    ///
    /// The App Tracking Transparency prompt is chained off the *completion* of
    /// the notification request — NOT fired independently at launch. Two system
    /// alerts can't be on screen at once, so requesting ATT while the
    /// notification alert is still up makes it silently no-op and never display
    /// (this is exactly why the ATT prompt was invisible in build 7). Firing it
    /// ~0.5s after the notification prompt is dismissed — regardless of whether
    /// notifications were granted — means the app is active with no alert up, so
    /// the ATT prompt actually appears.
    private func requestPushAuthorization() {
        // Screenshot/demo: never prompt — the system alert would cover the UI.
        if DemoMode.isActive { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            if granted {
                Task { @MainActor in UIApplication.shared.registerForRemoteNotifications() }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                Self.requestTrackingAuthorization()
            }
        }
    }

    /// Present the App Tracking Transparency prompt. The system shows it only
    /// once per install and only while the app is active with no other system
    /// alert on screen — callers must satisfy that (see `requestPushAuthorization`).
    @MainActor private static func requestTrackingAuthorization() {
        ATTrackingManager.requestTrackingAuthorization { _ in }
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        #if canImport(FirebaseMessaging)
        // Firebase exchanges the APNs token for an FCM token (delivered via the
        // MessagingDelegate below). Without Firebase there's nothing the FCM-based
        // backend can use, so we don't ship the raw APNs token.
        Messaging.messaging().apnsToken = deviceToken
        #endif
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // No-op: without a token, push simply won't arrive (visible in logs).
    }
}

// MARK: Foreground presentation + taps

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge] // show pushes while the app is foregrounded
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await PushRouter.shared.handle(response.notification.request.content.userInfo)
    }
}

// MARK: FCM token → backend

#if canImport(FirebaseMessaging)
extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in
            PushTokens.fcm = fcmToken
            await PushRegistrar.send(fcmToken)
        }
    }
}
#endif

/// Ships an FCM token to the API (best-effort; also re-sent on sign-in via
/// `AppModel.registerDevice`, which reads `PushTokens.fcm`).
enum PushRegistrar {
    @MainActor static func send(_ token: String) async {
        try? await APIClientHolder.shared?.devices.register(info: .current(), pushToken: token)
    }
}
