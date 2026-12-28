import Foundation

/// Sends one message while the person looks at the button. It repeats the same message for a
/// short time and leaves nothing behind that could still go out later, when the room it
/// invites to is long closed.
struct Delivery: Sendable {
    /// Why it did not arrive.
    struct Refusal: Error, Equatable, Sendable {
        let reason: OutboxMessage.Failure
        /// What the server answered. 0 when it did not.
        var status = 0
    }

    let api: OnvoAPI
    var limit = Duration.seconds(12)
    var sleep: Sleep = Pause.real

    /// Nil when it arrived. It ends early with the task that waits for it.
    func send(_ message: OutboxMessage) async -> Refusal? {
        let work = Task { await attempt(message) }
        let timer = Task { [sleep, limit] in
            if (try? await sleep(limit)) != nil { work.cancel() }
        }
        defer { timer.cancel() }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    private func attempt(_ message: OutboxMessage) async -> Refusal? {
        var message = message
        var status = 0
        while true {
            message.attempts += 1
            do {
                try await request(message)
                return nil
            } catch {
                guard let error = APIError.shown(error), !Task.isCancelled else { return Refusal(reason: .other, status: status) }
                status = error.httpStatus
                switch message.next(after: error) {
                case .fail(let reason): return Refusal(reason: reason, status: status)
                case .retry(let pause):
                    guard (try? await sleep(.seconds(pause))) != nil else { return Refusal(reason: .other, status: status) }
                }
            }
        }
    }

    /// The answer does not say when somebody is blocked, and neither does the app.
    private func request(_ message: OutboxMessage) async throws {
        switch message.chat {
        case .direct(let user):
            _ = try await api.direct.send(DirectMessageDraft(
                client_id: message.id, recipient_id: try user.wireID(), body: message.body, media: message.game?.share))
        case .group(let group):
            _ = try await api.groups.send(GroupMessageDraft(
                client_id: message.id, body: message.body, media: message.game?.share), to: group)
        }
    }
}
