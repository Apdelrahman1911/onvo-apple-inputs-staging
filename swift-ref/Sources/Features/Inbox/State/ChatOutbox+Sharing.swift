import Foundation

extension ChatOutbox {
    /// Sends from a share sheet: tries for 20 seconds, then the caller shows the failure.
    ///
    /// Nothing is kept for later. When the person taps again with the same content, the message
    /// goes out under the same ID, so two taps on a slow network never send twice.
    /// - Parameter story: answers this story in private. Text only.
    func deliver(_ message: OutboxMessage, story: String? = nil) async throws {
        var attempt = message
        if let last = shares[message.chat], last.body == message.body, last.game == message.game { attempt = last }
        shares[message.chat] = attempt

        let sending = attempt
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.deliverRepeatedly(sending, story: story) }
            group.addTask { [sleep] in
                try await sleep(Rules.share)
                throw APIError.transport(URLError(.timedOut))
            }
            defer { group.cancelAll() }
            try await group.next()
        }
        shares[message.chat] = nil
    }

    private func deliverRepeatedly(_ message: OutboxMessage, story: String?) async throws {
        var message = message
        while true {
            message.attempts += 1
            do {
                _ = try await send(message, story: story)
                return
            } catch let error as APIError {
                guard case .retry(let seconds) = message.next(after: error) else { throw error }
                try await sleep(.seconds(seconds))
            }
        }
    }
}

#if canImport(UIKit)
import Observation
import UIKit

extension ChatOutbox {
    /// Waiting messages go out as soon as there is a chance, and a message that is being sent
    /// gets a moment to finish when the app is left.
    func followApp() {
        observe(UIApplication.didBecomeActiveNotification) { $0.resume() }
        observe(UIApplication.didEnterBackgroundNotification) { $0.finishInBackground() }
        followNetwork()
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (ChatOutbox) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        })
    }

    private func followNetwork() {
        withObservationTracking {
            _ = NetworkStatus.shared.isOnline
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if NetworkStatus.shared.isOnline { self.resume() }
                self.followNetwork()
            }
        }
    }

    private func finishInBackground() {
        guard isSending else { return }
        let app = UIApplication.shared
        var assertion = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard assertion != .invalid else { return }
            app.endBackgroundTask(assertion)
            assertion = .invalid
        }
        assertion = app.beginBackgroundTask(withName: "me.onvo.app.outbox") { end() }
        Task {
            await idle()
            end()
        }
    }
}
#endif
