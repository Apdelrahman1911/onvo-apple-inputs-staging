import Intents
import UIKit
import UserNotifications

/// The buttons on a notification: answer a message, like a reply or follow somebody back, without opening the app.
///
/// The server names the category, see `push-alert.ts`.
@MainActor
enum PushButtons {
    static let reply = "reply", read = "read", like = "like", follow = "follow"
    /// Leads into the app, like a tap on the notification.
    static let join = "join"
    static let joinCrew = "joinCrew", declineCrew = "declineCrew"

    /// In the language of the app, so again whenever that changes.
    static func register() {
        let message = category(PushAlert.message, [
            UNTextInputNotificationAction(identifier: reply, title: tr("inbox.reply"), options: [], icon: icon(.reply),
                                          textInputButtonTitle: tr("dm.send"), textInputPlaceholder: tr("inbox.composer.placeholder")),
            UNNotificationAction(identifier: read, title: tr("inbox.row.markRead"), options: [], icon: icon(.checkDouble)),
        ])
        let others = [
            category("question", []),
            category("reply", [UNNotificationAction(identifier: like, title: tr("post.like"), options: [], icon: icon(.heart))]),
            category("follow", [UNNotificationAction(identifier: follow, title: tr("push.followBack"), options: [], icon: icon(.personPlus))]),
            category("room", [UNNotificationAction(identifier: join, title: tr("rooms.join"), options: [.foreground], icon: icon(.door))]),
            // Into the app, because somebody without Plus gets to it from there.
            category("crew", [UNNotificationAction(identifier: joinCrew, title: tr("crew.join"), options: [.foreground], icon: icon(.people)),
                              UNNotificationAction(identifier: declineCrew, title: tr("crew.decline"), options: [], icon: icon(.close))]),
        ]
        UNUserNotificationCenter.current().setNotificationCategories(Set([message] + others))
    }

    private static func category(_ id: String, _ actions: [UNNotificationAction]) -> UNNotificationCategory {
        // Where the phone hides what a notification says, this stands in its place.
        UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: ["INSendMessageIntent"],
                               hiddenPreviewsBodyPlaceholder: tr(id == PushAlert.message ? "push.hidden.message" : "push.hidden"), options: [])
    }

    private static func icon(_ icon: OnvoIcon) -> UNNotificationActionIcon {
        UNNotificationActionIcon(templateImageName: icon.assetName(filled: false))
    }

    /// Whether the button does its work without the app.
    static func isQuiet(_ id: String) -> Bool { [reply, read, like, follow, declineCrew].contains(id) }

    /// The app may have been started just for this, without any screen.
    static func pressed(_ response: UNNotificationResponse) async {
        let content = response.notification.request.content, push = PushLink(content.userInfo)
        let time = UIApplication.shared.beginBackgroundTask(withName: "Notification button")
        defer { UIApplication.shared.endBackgroundTask(time) }
        let app = AppModel.shared
        await app.bootstrap()
        // Another account may be signed in by now.
        guard app.isMember else { return }
        if let recipient = push.recipient, await app.authenticator.account != recipient { return }
        let words = (response as? UNTextInputNotificationResponse)?.userText
        await press(response.actionIdentifier, words: words, push, content.userInfo, in: app)
        await app.refreshStatus()
    }

    private static func press(_ id: String, words: String?, _ push: PushLink, _ payload: [AnyHashable: Any], in app: AppModel) async {
        switch id {
        case reply:
            guard let place = push.place, let words, !words.allSatisfy(\.isWhitespace) else { return }
            let message = OutboxMessage(to: place.chat, body: words)
            // Without a connection it waits with everything else that is not sent yet, and nothing is lost.
            if await Delivery(api: app.api).send(message) != nil { app.session.outbox.enqueue(message) }
            await markRead(place, in: app)
        case read:
            if let place = push.place { await markRead(place, in: app) }
        case like:
            if let message = payload["message_id"] as? String { _ = try? await app.api.engage.setLiked(true, messageId: message) }
        case follow:
            if let person = payload["actor_id"] as? String { _ = try? await app.api.follows.setFollowing(true, target: person) }
        case declineCrew:
            if let leader = payload["actor_id"] as? String { try? await app.api.crew.decline(leader) }
        case joinCrew:
            // Without Plus the profile that opens now still has the question on it.
            guard let leader = payload["actor_id"] as? String, (try? await app.api.crew.join(leader)) != nil else { return }
            app.toasts.success(tr("crew.joined", ["name": payload["actor_username"] as? String ?? ""]))
        default: break
        }
    }

    private static func markRead(_ place: PushLink.Place, in app: AppModel) async {
        switch place.chat {
        case .direct(let person): try? await app.api.direct.markRead(person, through: place.message)
        case .group(let group): try? await app.api.groups.markRead(group, through: place.message)
        }
        ChatPresence.clearNotifications(of: place.chat)
    }
}

extension AppLink {
    /// The phone suggests a chat, for example in Siri. Its name is the one the notifications of the chat are stacked under.
    init?(suggested activity: NSUserActivity) {
        guard let name = (activity.interaction?.intent as? INSendMessageIntent)?.conversationIdentifier else { return nil }
        if name.hasPrefix("dm-") { self = .direct(String(name.dropFirst(3))) } else if name.hasPrefix("group-") { self = .group(String(name.dropFirst(6))) } else { return nil }
    }
}
