import Foundation

/// Notification observers that end with their owner. Handlers run on the main thread.
final class NotificationTokens {
    private var tokens: [any NSObjectProtocol] = []

    func observe(_ name: Notification.Name, object: AnyObject? = nil, _ handler: @escaping @Sendable (Notification) -> Void) {
        tokens.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main, using: handler))
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
}
