import Foundation
import Observation

/// One open chat: its messages, who is in it, and whether the viewer may write.
@MainActor @Observable
final class ChatModel {
    enum Phase: Equatable {
        case loading, ready
        /// Nothing saved and nothing loaded.
        case failed
        /// The viewer is not in this group any more.
        case gone
    }

    /// Something to say once, in the words of the view.
    enum Notice { case actionFailed, unavailable, networkError }

    /// Where the view should scroll to, with a short highlight.
    struct Spot: Equatable {
        let line: String
        let id = UUID()
    }

    let chat: ChatID
    let viewer: String?
    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored let outbox: ChatOutbox
    @ObservationIgnored private let source: ChatSource

    private(set) var phase: Phase = .loading
    private(set) var error: APIError?
    private(set) var lines: [ChatLine] = []
    /// A message far above the loaded ones, shown alone with a gap below it.
    private(set) var island: ChatLine?
    private(set) var hasOlder = false
    private(set) var isLoadingOlder = false
    private(set) var olderFailed = false
    /// The last read of the newest messages worked, so what is on screen is what there is.
    private(set) var isFresh = false

    private(set) var person: Author?
    private(set) var group: ChatGroup?
    var isMuted = false
    var theme: ChatSkin?
    var isBlocked = false
    private(set) var isGone = false
    /// Nil also while nothing is known yet. Then the composer stays, and sending waits.
    private(set) var lock: ChatLock?
    private(set) var isKnown = false
    /// An unread message that names the viewer and was not on the screen yet.
    private(set) var mention: String?
    /// Counts receipts that did not get through, so the view tries again.
    private(set) var failedReceipts = 0

    var notice: Notice?
    private(set) var spot: Spot?

    @ObservationIgnored var history = ChatHistory()
    @ObservationIgnored private var state: DirectThreadPage.State?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var readAgain = false
    @ObservationIgnored private var reads = 0
    @ObservationIgnored private var receipts: Set<String> = []
    @ObservationIgnored private var seenMentions: Set<String> = []
    /// Reading a group takes its mention off the list, so the list has to be asked first.
    private var knowsMention: Bool
    @ObservationIgnored private var knowsPerson = false
    @ObservationIgnored private var handled: Set<String> = []
    /// Changes that the server has not confirmed yet, by message.
    @ObservationIgnored var pending: [String: ChatMessage] = [:]
    @ObservationIgnored var islandMessage: ChatMessage?

    init(chat: ChatID, person: Author? = nil, viewer: String?, api: OnvoAPI, outbox: ChatOutbox) {
        self.chat = chat
        self.person = person
        self.viewer = viewer
        self.api = api
        self.outbox = outbox
        source = ChatSource(chat: chat, api: api)
        if case .direct = chat { knowsMention = true } else { knowsMention = false }
    }

    // MARK: Loading

    /// Shows the saved copy at once and reads the chat after it.
    func load() async {
        await outbox.ready()
        if phase == .loading, history.isEmpty {
            if let saved = await source.saved(), history.isEmpty, phase == .loading {
                take(saved)
                history.replace(with: [saved.page])
                show()
            }
        }
        if let place = outbox.takePlace(in: chat) {
            await refresh()
            await show(message: place)
        } else {
            await refresh()
        }
    }

    /// For the page about a group. It leaves the place to open at to the chat itself.
    func loadInfo() async {
        if let saved = await source.saved(), group == nil { take(saved) }
        await refresh()
    }

    /// Reads the newest messages again. Calls during a read lead to one more.
    func refresh() async {
        if let reading {
            readAgain = true
            return await reading.value
        }
        let task = Task {
            repeat {
                readAgain = false
                await readNewest()
            } while readAgain
            // Cleared here: whoever waited may go on first, and must be able to ask again.
            reading = nil
        }
        reading = task
        await task.value
    }

    private func readNewest() async {
        reads += 1
        do {
            let answer = try await source.page()
            var pages = [answer.page]
            if !history.refresh(answer.page) {
                while pages.count < 3, !history.reaches(pages), let cursor = pages.last?.cursor {
                    pages.append(try await source.page(cursor: cursor, limit: 50).page)
                }
                history.replace(with: pages)
            }
            take(answer)
            updateLock()
            // The server knows about the block, so nothing that waits can go out any more.
            if answer.state?.restriction == .blocking, outbox.holdsAnything(for: chat) { outbox.clear(chat) }
            outbox.settle(chat, with: answer.page.items)
            error = nil
            isFresh = true
            phase = .ready
            show()
        } catch {
            guard let shown = APIError.shown(error) else { return }
            isFresh = false
            failed(shown)
        }
    }

    private func failed(_ error: APIError) {
        if error.httpStatus == 404 || error.httpStatus == 403 {
            history = ChatHistory()
            if case .group = chat {
                outbox.clear(chat)
                phase = .gone
            } else {
                // Nobody has this ID, or it is the viewer's own.
                isGone = true
                isKnown = true
                lock = .closed
                phase = .ready
            }
            show()
        } else {
            self.error = error
            // Without a connection the saved copy is what is known.
            updateLock()
            phase = lines.isEmpty && !isKnown ? .failed : .ready
        }
    }

    private func take(_ answer: ChatSource.Answer) {
        if let state = answer.state {
            self.state = state
            isMuted = state.muted
            theme = state.theme
        }
        if let group = answer.group {
            self.group = group
            isMuted = group.muted
            theme = group.theme
        }
    }

    #if DEBUG
    /// For previews.
    func fill(_ answer: ChatSource.Answer) {
        take(answer)
        updateLock()
        history.replace(with: [answer.page])
        show()
    }
    #endif

    func updateLock() {
        if let group {
            lock = .group(group, viewer: viewer)
        } else if let state {
            lock = .direct(state, isBlocked: isBlocked, isGone: isGone)
        } else { return }
        isKnown = true
    }

    /// The person's face, and whether the account is still there.
    func loadPerson() async {
        guard case .direct(let id) = chat else { return }
        guard !knowsPerson else { return knowsPerson = false }
        do {
            take(try await api.users.profile(idOrUsername: id))
        } catch let error as APIError where error.httpStatus == 404 {
            isGone = true
        } catch { return }
        updateLock()
    }

    /// The profile was just read, to find the account behind a name.
    func opened(with profile: Profile) {
        take(profile)
        knowsPerson = true
    }

    private func take(_ profile: Profile) {
        person = profile.author
        isBlocked = profile.isMuted
        isGone = profile.status != .active
    }

    /// The thread does not say which unread message names the viewer. The list of groups does.
    func findMention() async {
        guard case .group(let id) = chat, !knowsMention else { return }
        let row = try? await api.groups.list().items.first { $0.groupId == id }
        if let found = row?.mentionId, !seenMentions.contains(found) { mention = found }
        knowsMention = true
    }

    // MARK: Going back

    /// Goes on until a message was added: without a new row nothing would ask again.
    func loadOlder() async {
        guard !isLoadingOlder else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        olderFailed = false
        for _ in 0..<3 {
            guard history.hasMore, let cursor = history.cursor else { break }
            let revision = history.revision, before = history.messages.count
            do {
                let answer = try await source.page(cursor: cursor)
                // When something changed meanwhile, the page may be old or in the wrong place.
                guard history.add(older: answer.page, after: cursor, revision: revision) else {
                    // The page is newer than what is here, so that has to catch up first.
                    if history.cursor == cursor, history.revision == revision { await refresh() }
                    continue
                }
            } catch {
                olderFailed = APIError.shown(error) != nil
                return
            }
            if history.messages.count > before { break }
        }
        show()
    }

    /// Goes to a message and lights it up, loading it when it is further up.
    func show(message id: String) async {
        var steps = 0
        while line(of: id) == nil, steps < 3, history.hasMore {
            let before = history.cursor
            await loadOlder()
            if history.cursor == before { break }
            steps += 1
        }
        if line(of: id) == nil, let found = try? await source.page(anchor: id, limit: 1).page.items.first(where: { $0.id == id }) {
            islandMessage = found
            show()
        }
        guard let line = line(of: id) else { return notice = .unavailable }
        seen(mention: id)
        spot = Spot(line: line.id)
    }

    /// The message with the mention came on the screen by itself.
    func appeared(_ line: ChatLine) {
        if let viewer, line.message.mentions.contains(where: { $0.id == viewer }) { seen(mention: line.message.id) }
    }

    private func seen(mention id: String) {
        seenMentions.insert(id)
        if mention == id { mention = nil }
    }

    func line(of message: String) -> ChatLine? {
        if island?.message.id == message { return island }
        return lines.first { $0.message.id == message }
    }

    // MARK: What is on screen

    /// Puts the server's messages, the outbox and changes on their way together.
    func show() {
        let members = others.map { ChatMention(id: $0.id, username: $0.username) }
        let messages = history.messages.map { pending[$0.id] ?? $0 }
        var next = ChatTimeline.lines(messages, entries: outbox.entries(in: chat), identities: outbox.identities,
                                      chat: chat, viewer: viewer, members: members)
        for index in next.indices where next[index].entry == nil {
            guard let changed = pending[next[index].message.id], changed != next[index].message else { continue }
            next[index] = next[index].holding(changed)
        }
        if let found = islandMessage, history.messages.contains(where: { $0.id == found.id }) { islandMessage = nil }
        let alone = islandMessage.flatMap { ChatTimeline.lines([pending[$0.id] ?? $0], chat: chat, viewer: viewer).first }
        if island != alone { island = alone?.unmarked }
        if lines != next { lines = next }
        if hasOlder != history.hasMore { hasOlder = history.hasMore }
        if !isDirect, mention == nil, let viewer {
            mention = next.last { line in
                !line.isMine && !line.message.isSeen && line.message.mentions.contains { $0.id == viewer }
                    && !seenMentions.contains(line.message.id)
            }?.message.id
        }
        if phase == .loading || phase == .failed, !next.isEmpty { phase = .ready }
    }

    // MARK: Read receipts

    /// The newest message from others that the viewer has not seen yet.
    var unread: String? {
        guard isFresh, knowsMention, let message = lines.last(where: { !$0.isMine && !$0.message.isSeen && !$0.message.removed })?.message,
              !receipts.contains(message.id) else { return nil }
        return message.id
    }

    /// The other person sees this, so the view calls it only for messages that were on screen.
    /// - Returns: whether the server took it now.
    @discardableResult
    func markRead(through message: String) async -> Bool {
        guard receipts.insert(message).inserted else { return false }
        do {
            switch chat {
            case .direct(let id): try await api.direct.markRead(id, through: message)
            case .group(let id): try await api.groups.markRead(id, through: message)
            }
            return true
        } catch {
            // A refusal stays one, however often it is asked.
            if let status = APIError.shown(error)?.httpStatus, (400..<500).contains(status), status != 401, status != 429 { return false }
            try? await Task.sleep(for: .seconds(5))
            receipts.remove(message)
            failedReceipts += 1
            return false
        }
    }

    /// The outbox changed: a message went out, waits or failed.
    func outboxChanged() {
        show()
        let news = outbox.entries(in: chat).filter { entry in
            entry.message.state == .failed(.notAllowed) || entry.serverID != nil && !entry.isOnlyHere
        }.filter { handled.insert($0.id).inserted }
        guard !news.isEmpty else { return }
        // A refusal can mean that the chat has closed. Its state says why.
        if news.contains(where: { $0.serverID == nil }) { Task { await refresh() } } else { readSoon() }
    }

    /// The live connection normally tells about an own change. When it does not, read anyway.
    func readSoon() {
        let before = reads
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard let self, self.reads == before else { return }
            await self.refresh()
        }
    }
}
