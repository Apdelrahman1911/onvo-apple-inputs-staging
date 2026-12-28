import Intents
import UIKit
import UserNotifications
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

/// The latest token for pushes. It can arrive before anybody signs in, and
/// `AppModel.registerDevice` sends it with every login.
///
/// The server goes on sending to a token after its login has ended. So a token never outlives its
/// login: the next one gets another, or the pushes of the last account would show up on its phone.
@MainActor
enum PushTokens {
    static var fcm: String?
    private static let key = "onvo_push_token_left"
    private static var changing: Task<Bool, Never>?

    /// The token still belongs to a login that is over, because there was no network then.
    static var isLeftOver: Bool { UserDefaults.standard.bool(forKey: key) }

    #if canImport(FirebaseMessaging)
    /// The end of a login.
    static func leave() {
        let messaging = Messaging.messaging()
        messaging.isAutoInitEnabled = false
        guard fcm != nil || messaging.fcmToken != nil else { return }
        fcm = nil
        UserDefaults.standard.set(true, forKey: key)
        Task { await change() }
    }

    /// - Returns: false when the old token could not be given up. The next return to the app tries again.
    @discardableResult
    static func change() async -> Bool {
        if let changing { return await changing.value }
        guard isLeftOver else { return true }
        let task = Task {
            guard (try? await Messaging.messaging().deleteToken()) != nil else { return false }
            UserDefaults.standard.removeObject(forKey: key)
            return true
        }
        changing = task
        defer { changing = nil }
        return await task.value
    }

    /// Hands a token to the server, unless it is one of the last login.
    static func take(_ token: String) async {
        guard !isLeftOver, token != fcm else { return }
        fcm = token
        await AppDelegate.app?.registerDevice()
    }
    #endif
}

/// Registers with APNs and, when the Firebase Messaging SDK is present, exchanges the
/// APNs token for an FCM token and ships it to the backend. Also decides which way the
/// screen may turn. All Firebase code is gated behind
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
        if !DemoMode.isActive, FirebaseApp.app() == nil,
           let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let options = FirebaseOptions(contentsOfFile: path) {
            FirebaseApp.configure(options: options)
        }
        #endif
        UNUserNotificationCenter.current().delegate = self
        #if canImport(FirebaseMessaging)
        if FirebaseApp.app() != nil { Messaging.messaging().delegate = self }
        #endif
        return true
    }

    /// Set by the first view. A push that starts the app is tapped before that, so it waits here.
    @MainActor static weak var app: AppModel? {
        didSet {
            guard let app, let push = waitingPush else { return }
            waitingPush = nil
            app.receive(push)
        }
    }
    @MainActor private static var waitingPush: PushLink?

    /// The app is a portrait app on iPhone. A game may turn the screen while it runs.
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return .all }
        return Self.app?.play.supportedOrientations ?? .portrait
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        #if canImport(FirebaseMessaging)
        // Firebase exchanges the APNs token for an FCM token (delivered via the
        // MessagingDelegate below). Without Firebase there's nothing the FCM-based
        // backend can use, so we don't ship the raw APNs token.
        guard FirebaseApp.app() != nil else { return }
        Messaging.messaging().apnsToken = deviceToken
        Task { @MainActor in
            guard await PushTokens.change(), Self.app?.isMember == true else { return }
            // Off in Info.plist, so that Google hears of this phone only once it gets pushes.
            Messaging.messaging().isAutoInitEnabled = true
            if let token = try? await Messaging.messaging().token() { await PushTokens.take(token) }
        }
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
        // Without `.badge`: while the app is open it knows the right number, and sooner.
        let payload = notification.request.content.userInfo
        let isNews = await MainActor.run { Self.app?.shouldShow(payload) ?? true }
        return isNews ? [.banner, .list, .sound] : []
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == UNNotificationDismissActionIdentifier { return }
        if await PushButtons.isQuiet(response.actionIdentifier) { return await PushButtons.pressed(response) }
        if response.actionIdentifier == PushButtons.joinCrew { await PushButtons.pressed(response) }
        let push = PushLink(response.notification.request.content.userInfo)
        await MainActor.run {
            if let app = Self.app { app.receive(push) } else { Self.waitingPush = push }
        }
    }
}

// MARK: FCM token → backend

#if canImport(FirebaseMessaging)
extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in await PushTokens.take(fcmToken) }
    }
}
#endif

/// The permissions for pushes and for tracking. The app never asks at the start or after signing
/// in: `PushCard` does, where their use is plain to see.
@MainActor
enum PushPermission {
    static func registerIfGranted() async {
        if DemoMode.isActive { return }
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: UIApplication.shared.registerForRemoteNotifications()
        default: break
        }
    }

    /// After the answer about pushes, whatever it was. The system asks once and never again.
    static func askForTracking() async {
        if DemoMode.isActive { return }
        // Two system alerts can not be on screen at once: asking while the first one is still
        // closing makes the second one silently not appear.
        try? await Task.sleep(for: .milliseconds(500))
        _ = await ATTrackingManager.requestTrackingAuthorization()
    }

    static func showBadge(_ count: Int) {
        if DemoMode.isActive { return }
        UNUserNotificationCenter.current().setBadgeCount(count)
    }

    /// The end of a login. What arrives here from now on would be for somebody who left, also when
    /// the server could not be told.
    static func stop() {
        if DemoMode.isActive { return }
        UIApplication.shared.unregisterForRemoteNotifications()
        #if canImport(FirebaseMessaging)
        if FirebaseApp.app() != nil { PushTokens.leave() }
        #endif
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        // The chats that the phone may suggest, with the names and faces of the people.
        INInteraction.deleteAll(completion: nil)
    }
}
