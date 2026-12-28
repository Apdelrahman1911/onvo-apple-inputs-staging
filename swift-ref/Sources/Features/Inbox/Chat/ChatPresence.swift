import Foundation
import UserNotifications

/// The chat somebody is reading right now. Its messages need no banner.
@MainActor
enum ChatPresence {
    private(set) static var current: ChatID?
    /// How many pages show it. When an iPad window changes its size, the new page of a chat can
    /// be there before the old one has gone.
    private static var pages = 0

    static func entered(_ chat: ChatID) {
        pages = current == chat ? pages + 1 : 1
        current = chat
        clearNotifications(of: chat)
    }

    static func left(_ chat: ChatID) {
        guard current == chat else { return }
        pages -= 1
        if pages == 0 { current = nil }
    }

    /// Whether a push only repeats what is on the screen.
    static func isShowing(_ payload: [AnyHashable: Any]) -> Bool {
        current.map { concerns(payload, $0) } ?? false
    }

    /// Takes the messages of this chat off the lock screen.
    static func clearNotifications(of chat: ChatID) {
        Task {
            let center = UNUserNotificationCenter.current()
            let read = await center.deliveredNotifications().map(\.request)
                .filter { concerns($0.content.userInfo, chat) }.map(\.identifier)
            if !read.isEmpty { center.removeDeliveredNotifications(withIdentifiers: read) }
        }
    }

    private static func concerns(_ payload: [AnyHashable: Any], _ chat: ChatID) -> Bool {
        guard payload["type"] as? String == "message" else { return false }
        switch chat {
        case .direct(let id): return payload["kind"] as? String == "dm" && payload["actor_id"] as? String == id
        case .group(let id):
            return payload["kind"] as? String == "group" && (payload["group_id"] ?? payload["target_id"]) as? String == id
        }
    }
}
