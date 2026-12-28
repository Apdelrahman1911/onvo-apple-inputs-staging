import Foundation
import Observation

/// The stories of this login. Home, profiles and the viewer share it, and nothing else changes a story.
@MainActor @Observable
final class StoryTray {
    /// In the order of the server. Stories that ended are taken out by `prune`.
    private(set) var stories: LoadState<[Story]> = .idle
    /// Opened by a link or an alert and not in the row.
    private var visitors: [String: Story] = [:]
    /// The server said that these are gone.
    private(set) var gone: Set<String> = []
    /// The own story on its way out.
    let publisher: StoryPublisher

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored let requests: StoryRequests
    /// Unsent private answers, for as long as the app runs.
    @ObservationIgnored var replies: [String: String] = [:]
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var loadedAt: Date?
    /// False when the server had more than fit into one answer. Then stories of a person can be missing.
    @ObservationIgnored private var isComplete = false
    /// A story has ended since the last answer, so there may be others in its place.
    private var reloadAt: Date?
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// How many requests have left. One that has not can still serve everybody who asks.
    @ObservationIgnored private var departures = 0
    @ObservationIgnored private var likes: [String: SettledChange<Bool>] = [:]
    @ObservationIgnored private var seen: Set<String> = []
    @ObservationIgnored private var removed: Set<String> = []
    @ObservationIgnored private var captions: [String: String?] = [:]
    /// The open viewers. For a moment there are two, when one makes room for the next.
    @ObservationIgnored private var watchers: Set<UUID> = []
    private var isWatched: Bool { !watchers.isEmpty }
    @ObservationIgnored private var missedChange = false
    @ObservationIgnored private(set) lazy var views = StoryViews(
        requests: requests, sleep: sleep, now: now,
        send: { [api] in try await api.stories.view(storyId: $0) }, isGone: { [weak self] in self?.isGone($0) })

    static let freshness: TimeInterval = 60

    init(api: OnvoAPI, sleep: @escaping Sleep = Pause.real, now: @escaping () -> Date = { Date() }) {
        self.api = api
        self.sleep = sleep
        self.now = now
        requests = StoryRequests(sleep: sleep)
        publisher = StoryPublisher(api: api, sleep: sleep)
    }

    // MARK: Reading

    func story(_ id: String) -> Story? { stories.value?.first { $0.id == id } ?? visitors[id] }

    func rings(me: String?, blocked: Set<String> = []) -> StoryRings {
        StoryRings(stories.value ?? [], me: me, blocked: blocked, now: now())
    }

    /// My stories that still run. Without a plan the server takes the next one only when it has ended.
    func own(_ me: String?) -> [Story] { rings(me: me).own?.stories ?? [] }

    /// Everything known of the person behind this story, the oldest first.
    private func series(of story: Story) -> [Story] {
        let known = (stories.value ?? []) + visitors.values
        var ids: Set<String> = []
        let theirs = known.filter { $0.user.id == story.user.id && ids.insert($0.id).inserted && ($0.id == story.id || !isOver($0)) }
        return theirs.isEmpty ? [story] : theirs.oldestFirst()
    }

    func isOver(_ story: Story) -> Bool { gone.contains(story.id) || story.hasEnded(at: now()) }

    // MARK: Loading

    enum Reason {
        /// A place that shows stories came on screen. A fresh answer is good enough.
        case appeared
        /// Pulled down, published, deleted, followed or blocked.
        case changed
    }

    func refresh(_ reason: Reason = .appeared) async {
        // The row behind the viewer must not move. It catches up afterwards.
        guard !isWatched else {
            if reason == .changed || loadedAt == nil { missedChange = true }
            return
        }
        if reason == .appeared, let loadedAt, now().timeIntervalSince(loadedAt) < Self.freshness { return }
        // An answer that is on its way already may not know about the change. The first request
        // that leaves from now on does, whoever started it.
        let before = departures
        while let running = loading {
            await running.value
            if loading == running { loading = nil }
            if reason == .appeared || departures > before { return }
        }
        let task = Task { await load() }
        loading = task
        await task.value
        if loading == task { loading = nil }
    }

    private func load() async {
        if stories.value == nil {
            stories.begin()
            if let known = await api.client.cached(StoriesAPI.tray, as: [Readable<Story>].self) {
                show(known.compactMap(\.value))
            }
        }
        do {
            try await fetch()
        } catch {
            stories.finish(.failure(error))
        }
    }

    /// Asks the server now. Used after a publish whose answer got lost.
    @discardableResult
    func fetch(atOnce: Bool = false) async throws -> [Story] {
        let ask = { [api] in try await api.stories.tray() }
        let answer = try await atOnce ? requests.tapped(ask) : requests.quiet {
            departures += 1
            return try await ask()
        }
        loadedAt = now()
        isComplete = !answer.hasMore
        reloadAt = nil
        if isWatched { missedChange = true } else { show(answer.items) }
        return answer.items
    }

    /// Changes that were made here and that an answer may not know about win over it.
    func show(_ items: [Story]) {
        var ids: Set<String> = []
        stories = .loaded(items.compactMap { item in
            guard ids.insert(item.id).inserted, !removed.contains(item.id), !gone.contains(item.id),
                  !item.hasEnded(at: now()) else { return nil }
            return merged(item)
        })
    }

    private func merged(_ item: Story) -> Story {
        var item = item
        if seen.contains(item.id) { item.seen = true }
        if let caption = captions[item.id] { item.caption = caption }
        if let like = likes[item.id], like.isBusy { item.like(like.wanted) }
        return item
    }

    /// The story to begin with, and everything that plays with it.
    /// - Parameter order: what a row wants to play. Nil is everything of the person behind this story. Empty is the
    ///   same, but it begins with the first one that was not seen.
    func opening(_ id: String, order: [String]? = nil) async throws -> StoryOpening {
        let known = story(id)
        if let known, isEnough(order ?? [], for: known) {
            let theirs = order.flatMap { $0.contains(id) ? $0 : nil } ?? series(of: known).map(\.id)
            return begin(known, theirs, atUnseen: order == [])
        }
        let ask: @Sendable () async throws -> StorySeries = { [api] in try await api.stories.series(storyId: id) }
        let answer: StorySeries
        do {
            answer = try await known == nil ? requests.tapped(ask) : soon(ask)
        } catch {
            // Without a network, or with a slow one, what is here plays at once.
            guard let known, (error as? APIError)?.httpStatus != 404 else { throw error }
            return begin(known, series(of: known).map(\.id), atUnseen: order == [])
        }
        for story in answer.series + [answer.story] { visitors[story.id] = merged(story) }
        let story = story(id) ?? merged(answer.story)
        let theirs = if answer.series.contains(where: { $0.id == id }) { answer.series.oldestFirst().map(\.id) } else {
            // An old server, or a story that has ended and is for its author alone.
            isOver(story) ? [id] : series(of: story).map(\.id)
        }
        return begin(story, theirs, atUnseen: order == [])
    }

    /// A row of several people plays as it stands. One person has to be complete.
    private func isEnough(_ order: [String], for story: Story) -> Bool {
        if order.contains(story.id), order.contains(where: { id in self.story(id).map { $0.user.id != story.user.id } ?? false }) { return true }
        guard isComplete, let loadedAt else { return false }
        return order.contains(story.id) || now().timeIntervalSince(loadedAt) < Self.freshness
    }

    private func begin(_ story: Story, _ order: [String], atUnseen: Bool) -> StoryOpening {
        let unseen = atUnseen ? order.lazy.compactMap(self.story).first { !$0.seen && !self.isOver($0) } : nil
        return StoryOpening(story: unseen ?? story, order: order)
    }

    /// Nobody waits long for news of something that could play already.
    private func soon<Answer: Sendable>(_ ask: @escaping @Sendable () async throws -> Answer) async throws -> Answer {
        try await withThrowingTaskGroup(of: Answer.self) { group in
            group.addTask(operation: ask)
            group.addTask { [sleep] in
                try await sleep(.seconds(3))
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw CancellationError() }
            return first
        }
    }

    // MARK: Endings

    /// When something changes here without anybody touching it.
    var nextTurn: Date? { ((stories.value ?? []).compactMap(\.expiresAt) + [reloadAt].compactMap { $0 }).min() }

    /// Waits for that and does it. A view runs this again for every new `nextTurn`.
    func keepUp() async {
        guard let turn = nextTurn else { return }
        // A moment later, so that the clock is surely past it.
        let pause = max(0, turn.timeIntervalSince(now())) + 0.2
        guard (try? await sleep(.seconds(pause))) != nil else { return }
        prune()
        guard let due = reloadAt, due <= now() else { return }
        reloadAt = nil
        await refresh(.changed)
    }

    /// Takes out what has ended while it was on screen.
    func prune() {
        guard !isWatched else { return }
        removeOver()
    }

    private func removeOver() {
        guard let items = stories.value else { return }
        let left = items.filter { !isOver($0) }
        guard left.count < items.count else { return }
        stories = .loaded(left)
        // Several can end one after the other. One look a minute is enough for all of them.
        reloadAt = max(now(), (loadedAt ?? now()).addingTimeInterval(Self.freshness))
    }

    // MARK: The viewer

    func startWatching(_ viewer: UUID) { watchers.insert(viewer) }

    func stopWatching(_ viewer: UUID) {
        guard watchers.remove(viewer) != nil, !isWatched else { return }
        visitors = [:]
        removeOver()
        guard missedChange else { return }
        missedChange = false
        Task { await refresh(.changed) }
    }

    /// Marks the story as seen, and tells the server about it once.
    /// - Parameter tells: false for a guest, whom the server does not count.
    func saw(_ id: String, tells: Bool = true) {
        guard let story = story(id), !isOver(story) else { return }
        seen.insert(id)
        change(id) { $0.seen = true }
        if tells { views.add(story) }
    }

    func isGone(_ id: String) {
        gone.insert(id)
        if !isWatched, let items = stories.value { stories = .loaded(items.filter { $0.id != id }) }
    }

    /// When the account signs out. What is still waiting would count for the next person.
    func end() {
        views.stop()
        publisher.end()
    }

    // MARK: Changing

    /// Shows the tap at once and settles with the server afterwards.
    /// - Parameter failed: the like went back to what it was.
    func setLiked(_ liked: Bool, _ id: String, failed: @escaping (any Error) -> Void) {
        guard let story = story(id), !isOver(story) else { return }
        // After news from the server the old switch would start from the wrong side.
        let known = likes[id].flatMap { $0.isBusy || $0.confirmed == story.liked ? $0 : nil }
        let change = known ?? SettledChange(story.liked, sleep: sleep) { [api, requests] liked in
            _ = try await requests.tapped { try await api.stories.setLiked(liked, storyId: id) }
        } failed: { [weak self] confirmed, error in
            self?.change(id) { $0.like(confirmed) }
            if (error as? APIError)?.httpStatus == 404 { self?.isGone(id) } else { failed(error) }
        }
        likes[id] = change
        self.change(id) { $0.like(liked) }
        change.change(to: liked)
    }

    func setCaption(_ caption: String?, of id: String) async throws {
        guard let story = story(id) else { return }
        let before = captions[id]
        captions[id] = .some(caption)
        change(id) { $0.caption = caption }
        do {
            try await requests.tapped { try await api.stories.editCaption(storyId: id, caption: caption) }
        } catch {
            captions[id] = before
            change(id) { $0.caption = story.caption }
            throw error
        }
    }

    /// The ring goes at once and comes back when the server refuses.
    func delete(_ id: String) async throws {
        removed.insert(id)
        let before = stories.value
        if let before { stories = .loaded(before.filter { $0.id != id }) }
        do {
            try await requests.tapped { try await api.stories.remove(storyId: id) }
        } catch let error as APIError where error.httpStatus == 404 {
            // It had ended in the meantime.
        } catch {
            removed.remove(id)
            if let before, let place = before.firstIndex(where: { $0.id == id }), var items = stories.value,
               !items.contains(where: { $0.id == id }) {
                items.insert(before[place], at: min(place, items.count))
                stories = .loaded(items)
            }
            throw error
        }
    }

    private func change(_ id: String, _ edit: (inout Story) -> Void) {
        if var items = stories.value, let index = items.firstIndex(where: { $0.id == id }) {
            edit(&items[index])
            stories = .loaded(items)
        }
        if var visitor = visitors[id] {
            edit(&visitor)
            visitors[id] = visitor
        }
    }
}

/// Where a viewer begins, and what it plays.
struct StoryOpening: Equatable, Sendable {
    let story: Story
    let order: [String]
}

private extension Story {
    mutating func like(_ on: Bool) {
        guard on != liked else { return }
        liked = on
        likes = max(0, likes + (on ? 1 : -1))
    }
}
