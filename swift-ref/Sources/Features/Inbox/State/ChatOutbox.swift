import Foundation
import Observation

/// Messages on their way. They survive a bad network and a restart, and a repeated attempt
/// carries the same ID, so nothing arrives twice.
///
///     outbox.enqueue(OutboxMessage(to: chat, body: text))              // a chat: keeps trying
///     try await outbox.deliver(OutboxMessage(to: chat, body: text))    // a share sheet: 20 seconds
///
/// Messages of one chat go out one after the other, in the order they were written. Unfinished
/// text lives here too, and so does the message a chat should open at.
@MainActor @Observable
final class ChatOutbox {
    private(set) var entries: [OutboxEntry] = []
    private(set) var drafts: [ChatID: ChatDraft] = [:]

    @ObservationIgnored let api: OnvoAPI
    /// Keeps the messages of two accounts on one device apart.
    @ObservationIgnored let account: String?
    @ObservationIgnored let sleep: Sleep
    @ObservationIgnored private let store: ChatOutboxStore
    @ObservationIgnored private let login: Int
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private var lanes: [ChatID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pauses: [ChatID: Pausing] = [:]
    /// Rows keep their identity when the server's copy takes the place of the local one.
    @ObservationIgnored private(set) var identities: [String: String] = [:]
    @ObservationIgnored private var places: [ChatID: String] = [:]
    @ObservationIgnored var shares: [ChatID: OutboxMessage] = [:]
    @ObservationIgnored var observers: [any NSObjectProtocol] = []

    /// The newest login. Whatever an older one still has in its hands must not go out any more:
    /// it would be sent in the name of the next account.
    private static var latestLogin = 0
    private var isOver: Bool { hasEnded || login != Self.latestLogin }
    @ObservationIgnored private var hasEnded = false

    private struct Pausing {
        let task: Task<Void, Never>
        /// A new connection can not shorten a pause that the server asked for.
        let endsWithNetwork: Bool
    }

    enum Rules {
        /// After this long nobody expects the message to go out by itself any more.
        static let lifetime: TimeInterval = 24 * 60 * 60
        /// Chats that send at the same moment.
        static let parallel = 2
        /// How many messages that exist only here are kept.
        static let kept = 200
        static let share = Duration.seconds(20)
    }

    init(api: OnvoAPI, account: String?, store: ChatOutboxStore = .shared, sleep: @escaping Sleep = Pause.real) {
        self.api = api
        self.account = account
        self.store = store
        self.sleep = sleep
        Self.latestLogin += 1
        login = Self.latestLogin
        opening = Task { [weak self, store, login, account] in
            let archive = await store.open(account, login: login)
            self?.restore(archive)
        }
        #if canImport(UIKit)
        if account != nil { followApp() }
        #endif
    }

    deinit {
        opening?.cancel()
        lanes.values.forEach { $0.cancel() }
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Drafts and waiting messages of the last start are there.
    func ready() async { await opening?.value }

    private func restore(_ archive: OutboxArchive) {
        guard !hasEnded else { return }
        let known = archive.entries.map { entry in
            var entry = entry
            // Nobody knows whether these arrived. The same ID makes a second attempt safe.
            if entry.message.state == .sending { entry.message.state = .waiting }
            return entry
        }
        entries = known + entries
        drafts.merge(archive.drafts) { new, _ in new }
        startLanes()
    }

    // MARK: Messages of a chat

    func entries(in chat: ChatID) -> [OutboxEntry] { entries.filter { $0.chat == chat } }

    /// What a list row says before anything else: a message that did not go out.
    func hasFailure(in chat: ChatID) -> Bool {
        entries.contains { entry in
            if entry.chat == chat, case .failed = entry.message.state { true } else { false }
        }
    }

    /// Shows the message at once and sends it as soon as possible.
    /// - Parameter after: the time of the newest message in the chat.
    func enqueue(_ message: OutboxMessage, after: Date? = nil) {
        entries.append(OutboxEntry(message, after: after))
        startLanes()
    }

    /// Repeats the message under the same ID. Without a quote that is gone it is a new message.
    func retry(_ id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        let old = entries[index].message
        if old.state == .failed(.replyGone) {
            entries[index] = OutboxEntry(OutboxMessage(to: old.chat, body: old.body, game: old.game?.card), after: entries[index].after)
        } else if !old.isSettled {
            entries[index].message.state = .sending
            entries[index].retriedAt = Date()
            pauses[old.chat]?.task.cancel()
        }
        startLanes()
    }

    func discard(_ id: String) {
        entries.removeAll { $0.id == id }
        persist()
    }

    /// Changes a message that exists only on this device.
    func change(_ id: String, _ edit: (inout OutboxEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id && $0.isOnlyHere }) else { return }
        edit(&entries[index])
        persist()
    }

    func holdsAnything(for chat: ChatID) -> Bool { drafts[chat] != nil || entries.contains { $0.chat == chat } }

    /// The login is over. Nothing goes out any more, also not what waits for the network. The
    /// file goes when the next outbox opens, because only then it is known who comes next.
    func signedOut() {
        opening?.cancel()
        lanes.values.forEach { $0.cancel() }
        pauses.values.forEach { $0.task.cancel() }
        observers.forEach(NotificationCenter.default.removeObserver)
        (lanes, pauses, observers) = ([:], [:], [])
        (entries, drafts, shares, places) = ([], [:], [:], [:])
        hasEnded = true
    }

    /// The person left the group or blocked the other side.
    func clear(_ chat: ChatID) {
        lanes.removeValue(forKey: chat)?.cancel()
        pauses.removeValue(forKey: chat)?.task.cancel()
        entries.removeAll { $0.chat == chat }
        drafts[chat] = nil
        shares[chat] = nil
        persist()
    }

    /// The newest page of a chat arrived. Accepted messages it holds, and those it is already
    /// past, need no local copy any more.
    func settle(_ chat: ChatID, with page: [ChatMessage]) {
        let ids = Set(page.map(\.id))
        let newest = page.compactMap { Int($0.id) }.max() ?? 0
        let settled = entries.filter { entry in
            guard entry.chat == chat, let id = entry.serverID, !entry.isOnlyHere else { return false }
            return ids.contains(id) || newest > Int(id) ?? .max
        }
        guard !settled.isEmpty else { return }
        let gone = Set(settled.map(\.id))
        entries.removeAll { gone.contains($0.id) }
    }

    // MARK: Drafts

    func setDraft(_ draft: ChatDraft, in chat: ChatID) {
        let next = draft.isEmpty ? nil : draft
        guard drafts[chat] != next else { return }
        drafts[chat] = next
        persist()
    }

    // MARK: Where a chat opens

    /// Call it before opening a chat that should start at a certain message, such as a shared
    /// game or the target of a notification.
    func open(_ chat: ChatID, at message: String) { places[chat] = message }

    func takePlace(in chat: ChatID) -> String? { places.removeValue(forKey: chat) }

    // MARK: Sending

    /// The network is back, or the app is in front again.
    func resume() {
        pauses.values.filter(\.endsWithNetwork).forEach { $0.task.cancel() }
        startLanes()
    }

    var isSending: Bool { entries.contains { $0.message.state == .sending } }

    /// Resolves when no attempt is running, for the time in the background.
    func idle() async {
        for (chat, lane) in lanes where pauses[chat] == nil { await lane.value }
    }

    private func startLanes() {
        persist()
        guard !isOver else { return }
        for entry in entries where entry.isOpen && lanes[entry.chat] == nil {
            guard lanes.count - pauses.count < Rules.parallel else { return }
            let chat = entry.chat
            lanes[chat] = Task { [weak self] in
                await self?.opening?.value
                while !Task.isCancelled, let pause = await self?.step(in: chat) { await pause.value }
                guard !Task.isCancelled else { return }
                self?.lanes[chat] = nil
                // Another chat may have waited for its turn.
                self?.startLanes()
            }
        }
    }

    /// Sends the next message of a chat. Returns what to wait for before the next step, or nil
    /// when there is nothing left to do. Nothing holds this object during a pause.
    private func step(in chat: ChatID) async -> Task<Void, Never>? {
        pauses[chat] = nil
        guard !isOver, let entry = entries.first(where: { $0.chat == chat && $0.isOpen }) else { return nil }
        guard Date().timeIntervalSince(entry.retriedAt ?? entry.message.createdAt) < Rules.lifetime else {
            update(entry.id) { $0.message.state = .failed(.other) }
            return Task {}
        }
        update(entry.id) {
            $0.message.state = .sending
            $0.message.attempts += 1
        }
        // On disk before the first request, or a crash could lose the message.
        await persist()?.value
        guard !Task.isCancelled, !isOver else { return nil }
        do {
            let sent = try await send(entry.message)
            guard !Task.isCancelled else { return nil }
            accepted(entry.id, as: sent.id)
        } catch {
            guard !Task.isCancelled, !isOver else { return nil }
            return await failed(entry.id, error as? APIError ?? .transport(error))
        }
        return Task {}
    }

    private func accepted(_ id: String, as serverID: String) {
        if serverID != OutboxEntry.nowhere { identities[serverID] = id }
        update(id) {
            $0.message.state = .sent
            $0.serverID = serverID
        }
        let extra = entries.filter(\.isOnlyHere).dropLast(Rules.kept)
        if !extra.isEmpty { entries.removeAll { entry in extra.contains { $0.id == entry.id } } }
        persist()
    }

    private func failed(_ id: String, _ error: APIError) async -> Task<Void, Never>? {
        guard let entry = entries.first(where: { $0.id == id }) else { return Task {} }
        switch entry.message.next(after: error) {
        case .retry(let seconds):
            let isNetwork = error.httpStatus == 0 || error.httpStatus >= 500
            // A server that wants less haste is not a missing connection.
            update(id) { $0.message.state = isNetwork ? .waiting : .sending }
            let pause = Task { [sleep] in _ = try? await sleep(.seconds(seconds)) }
            pauses[entry.chat] = Pausing(task: pause, endsWithNetwork: isNetwork)
            startLanes()
            return pause
        case .fail(let failure):
            // The server looks for the game before it recognizes a repeated message. So a room
            // that closed in the meantime refuses a message that did arrive the first time.
            if entry.message.game != nil, entry.message.attempts > 1, [404, 409].contains(error.httpStatus),
               let arrived = await arrival(of: entry) {
                accepted(id, as: arrived)
            } else {
                update(id) { $0.message.state = .failed(failure) }
            }
            persist()
            return Task {}
        }
    }

    private func arrival(of entry: OutboxEntry) async -> String? {
        let own: [ChatMessage]
        switch entry.chat {
        case .direct(let peer):
            own = (try? await api.direct.thread(peer).items.filter { $0.senderId != peer }) ?? []
        case .group(let group):
            own = (try? await api.groups.thread(group).items.filter { $0.senderId == account }) ?? []
        }
        return own.first { identities[$0.id] == nil && entry.matches($0) }?.id
    }

    func send(_ message: OutboxMessage, story: String? = nil) async throws -> SentMessage {
        // A quoted message that only exists here has no number, and means nothing to the server.
        let reply = message.reply.flatMap { try? $0.id.wireID() }
        switch message.chat {
        case .direct(let peer):
            return try await api.direct.send(DirectMessageDraft(
                client_id: message.id, recipient_id: try peer.wireID(), body: message.body,
                reply_to: reply, media: message.game?.share, story_id: try story?.wireID()))
        case .group(let group):
            return try await api.groups.send(GroupMessageDraft(
                client_id: message.id, body: message.body, reply_to: reply, media: message.game?.share), to: group)
        }
    }

    // MARK: Disk

    private func update(_ id: String, _ edit: (inout OutboxEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        edit(&entries[index])
    }

    @discardableResult
    private func persist() -> Task<Void, Never>? {
        guard account != nil, !isOver else { return nil }
        revision += 1
        let archive = OutboxArchive(entries: entries.filter { $0.serverID == nil || $0.isOnlyHere }, drafts: drafts)
        return Task { [store, login, revision, opening] in
            // What is on disk has to be read before it is replaced.
            await opening?.value
            await store.save(archive, login: login, revision: revision)
        }
    }
}

extension OutboxMessage {
    /// The server has it. There is nothing left to try.
    var isSettled: Bool { state == .sent }
}
