import Foundation
import OnvoPlay
import UserNotifications

/// What happens in the room while the player is outside the app, as notifications of this
/// phone. It never asks for permission, and private messages never appear here.
@MainActor
struct RoomAlerts {
    enum News: Equatable {
        /// Somebody waits at the door. Only people who may decide hear about it.
        case request(name: String, room: String)
        /// The host let the player in.
        case admitted(room: String)
        case ended(room: String)
        /// The host picked another game for everybody.
        case switched(room: String, game: String)
    }

    private static let host = "onvo.play.host"
    private static let news = "onvo.play.news"
    /// A little less than the time the system gives an app without voice, so that a glance at
    /// another app stays quiet. After it the room waits one minute for its host.
    private static let hostDelay: TimeInterval = 25
    private static let hostGrace: TimeInterval = 60

    var center: UNUserNotificationCenter = .current()

    /// Tells a host in time that the room is about to close. The system delivers it even when
    /// the app is gone by then.
    /// - Parameter isClosing: the app is being closed, so nothing is left to wait for.
    /// - Returns: when the room closes.
    @discardableResult
    func scheduleHostReturn(to room: RoomSnapshot, of game: Game.ID, isClosing: Bool = false) -> Date {
        let delay = isClosing ? 1 : Self.hostDelay
        add(Self.host, title: tr("player.notify.hostTitle"), body: tr("player.notify.hostBody", ["room": room.name]),
            link: Self.link(to: room.id, of: game), trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
        return Date(timeIntervalSinceNow: delay + Self.hostGrace)
    }

    /// The newest replaces the one before.
    func show(_ news: News, title: String, room: String?, game: Game.ID) {
        let body = switch news {
        case .request(let name, let room): tr("player.notify.request", ["name": name, "room": room])
        case .admitted(let room): tr("player.notify.admitted", ["room": room])
        case .ended(let room): tr("player.notify.ended", ["room": room])
        case .switched(let room, let game): tr("player.notify.switched", ["room": room, "game": game])
        }
        let link = room.map { Self.link(to: $0, of: game) } ?? ["type": "system", "kind": "game", "game": game]
        add(Self.news, title: title, body: body, link: link, trigger: nil)
    }

    func cancelHostReturn() { remove([Self.host]) }

    /// Back in the app everything is on the screen.
    func clear() { remove([Self.host, Self.news]) }

    /// The words of a push about a room, so a tap leads to it also after a new start.
    private static func link(to room: String, of game: Game.ID) -> [String: String] {
        ["type": "system", "kind": "room_ready", "game": game, "room_id": room]
    }

    private func add(_ id: String, title: String, body: String, link: [String: String], trigger: UNNotificationTrigger?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = link
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private func remove(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
