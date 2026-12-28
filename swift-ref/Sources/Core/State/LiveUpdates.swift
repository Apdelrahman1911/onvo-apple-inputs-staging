import Foundation
import Observation

/// Tells screens when something of this account changed on the server.
///
/// There is one per login, with one connection. The shell calls `start()` while the app is in
/// front and `stop()` when it is not. The server never sends content, only what to read again:
///
///     .task { for await _ in live.changes(of: .groups) { await groups.refresh() } }
///
/// Such a loop also runs once after every new connection, because nothing that happened
/// before it is repeated. While there is no connection it runs from time to time, so a screen
/// needs no polling of its own.
@MainActor @Observable
final class LiveUpdates {
    private(set) var isConnected = false
    /// Nil until the server has sent them. The last known numbers stay while offline.
    private(set) var counts: AccountCounts?

    @ObservationIgnored private let stream: EventStream
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private var connection: Task<Void, Never>?
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var backoff = Backoff()
    @ObservationIgnored private var changeListeners: [UUID: Listener] = [:]
    @ObservationIgnored private var countListeners: [UUID: AsyncStream<AccountCounts>.Continuation] = [:]

    private enum Rules {
        /// Changes come in groups. This collects them before a screen reads again.
        static let collect = Duration.milliseconds(100)
        /// The shortest pause between two updates of one listener.
        static let gap = Duration.milliseconds(550)
        static let untilReady = Duration.seconds(12)
        static let polls = [5, 10, 15, 30].map(Duration.seconds)
        /// One event is a few bytes. Something larger is not from our server.
        static let eventBytes = 2048
    }

    init(client: APIClient, transport: any EventStreamTransport, sleep: @escaping Sleep = Pause.real) {
        stream = EventStream(client: client, transport: transport, limit: Rules.eventBytes, sleep: sleep)
        self.sleep = sleep
    }

    #if !canImport(FoundationNetworking)
    convenience init(client: APIClient) {
        self.init(client: client, transport: URLSessionEventTransport())
    }
    #endif

    deinit {
        connection?.cancel()
        polling?.cancel()
    }

    // MARK: Connection

    /// Does nothing when it already runs.
    func start() {
        guard connection == nil else { return }
        backoff.reset()
        connect()
    }

    func stop() {
        connection?.cancel()
        connection = nil
        disconnected()
        polling?.cancel()
        polling = nil
    }

    /// The network is back: try now instead of after the pause.
    func retryNow() {
        guard connection != nil, !isConnected else { return }
        connection?.cancel()
        backoff.reset()
        connect()
    }

    /// For the end of a login. Listeners end too, and nothing of the account stays behind.
    func reset() {
        stop()
        counts = nil
        changeListeners.values.forEach { $0.mailbox?.close() }
        changeListeners = [:]
        countListeners.values.forEach { $0.finish() }
        countListeners = [:]
    }

    private func connect() {
        poll()
        // The loop never holds this object while it waits, so `deinit` can end a forgotten one.
        connection = Task { [weak self, stream, sleep] in
            while !Task.isCancelled {
                let end = await Self.readOnce(stream) { [weak self] event in
                    guard let self, !Task.isCancelled else { throw CancellationError() }
                    return self.receive(event)
                }
                guard let pause = self?.pause(after: end) else { return }
                try? await sleep(pause)
            }
        }
    }

    /// Reads one connection to its end and returns the reason for it.
    private static func readOnce(_ stream: EventStream,
                                 _ receive: @MainActor (AccountEvent) throws -> Duration?) async -> any Error {
        var reader = AccountEventReader()
        do {
            try await stream.read(.get("events/stream"), silence: Rules.untilReady) { message in
                try reader.read(message).flatMap(receive)
            }
        } catch {
            return error
        }
    }

    /// How long to wait before the next attempt, or nil when there is no point in one.
    private func pause(after end: any Error) -> Duration? {
        // Another connection may have taken over.
        guard !Task.isCancelled else { return nil }
        disconnected()
        if let error = end as? APIError, error.httpStatus == 401 {
            // Not a member, or the login is over. The session decides what happens next.
            stop()
            return nil
        }
        // Whatever else went wrong, the next connection starts with a fresh read.
        poll()
        guard case EventStream.Ending.refused(_, let retryAfter) = end else { return backoff.next() }
        return backoff.next(atLeast: retryAfter)
    }

    /// Returns how long the connection may be quiet from now on, when that changes.
    private func receive(_ event: AccountEvent) -> Duration? {
        switch event {
        case .ready(let idle):
            isConnected = true
            polling?.cancel()
            polling = nil
            post(.all)
            return idle * 2 + .seconds(5)
        case .changed(let topics):
            backoff.reset()
            post(topics)
        case .counts(let new):
            counts = new
            countListeners.values.forEach { $0.yield(new) }
        case .alive:
            backoff.reset()
        }
        // `ready` and the first `counts` follow every connect. They prove nothing yet, and a
        // server that accepts and closes must not be asked again without a growing pause.
        return nil
    }

    private func disconnected() {
        if isConnected { isConnected = false }
    }

    /// Without a connection screens still read again now and then, chats first.
    private func poll() {
        guard polling == nil else { return }
        polling = Task { [weak self, sleep] in
            var round = 0
            while !Task.isCancelled {
                let pause = Rules.polls[min(round, Rules.polls.count - 1)] * Double.random(in: 0.9...1.1)
                guard (try? await sleep(pause)) != nil, let self else { return }
                self.post(round < 2 ? .chats : .all)
                round += 1
            }
        }
    }

    // MARK: Listeners

    /// The topics to read again, each time some of these changed. Ends when the login ends or
    /// the task that listens is cancelled.
    func changes(of topics: AccountTopics) -> AsyncStream<AccountTopics> {
        let id = UUID()
        let mailbox = Mailbox<AccountTopics> { $0.union($1) }
        changeListeners[id] = Listener(topics: topics, mailbox: mailbox)

        // Asked for the next update, the listener has finished with the last one.
        let updates = PacedMailbox(mailbox: mailbox, collect: Rules.collect, gap: Rules.gap, sleep: sleep)
        return AsyncStream {
            await updates.next()
        } onCancel: { [weak self] in
            Task { @MainActor in
                mailbox.close()
                self?.changeListeners[id] = nil
            }
        }
    }

    /// Every new set of numbers. A view reads `counts` instead.
    func countUpdates() -> AsyncStream<AccountCounts> {
        let id = UUID()
        let (updates, continuation) = AsyncStream<AccountCounts>.makeStream(bufferingPolicy: .bufferingNewest(1))
        countListeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.countListeners[id] = nil }
        }
        if let counts { continuation.yield(counts) }
        return updates
    }

    private func post(_ topics: AccountTopics) {
        // A stream that nobody holds any more took its mailbox with it.
        changeListeners = changeListeners.filter { $0.value.mailbox != nil }
        for listener in changeListeners.values {
            let part = topics.intersection(listener.topics)
            if !part.isEmpty { listener.mailbox?.post(part) }
        }
    }

    private struct Listener {
        let topics: AccountTopics
        weak var mailbox: Mailbox<AccountTopics>?
    }
}
