import Foundation
import Observation
import UIKit

/// The feeds of Home, or the public one for guests, and what the ranking learns from them.
@MainActor @Observable
final class HomeModel {
    typealias Feed = AppLink.HomeFeed

    let forYou: PostListModel
    let following = PostListModel(.following) { $0.feed.followingSource() }
    let games = PostListModel(.latest) { $0.feed.gamesSource() }
    let latest = PostListModel(.latest) { api in
        PageSource { position in
            var cursor: String?
            if case .cursor(let next) = position { cursor = next }
            return ListPage(try await api.feed.latest(cursor: cursor))
        }
    }

    private(set) var suggested: SuggestedPeople?
    /// Newer posts that are ready, by feed. They wait until the reader wants them.
    private(set) var newPosts: Set<Feed> = []

    /// What the views report. Nothing draws them, so scrolling does not redraw the page.
    @ObservationIgnored var isAtTop: [Feed: Bool] = [:]
    @ObservationIgnored private(set) var visits: [Feed: FeedVisits] = [:]
    @ObservationIgnored private var waiting: (source: HomeFeedSource, page: Page<Message>)?
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var followsChanged = false
    @ObservationIgnored private var refreshing: [Feed: Task<Void, Never>] = [:]
    @ObservationIgnored private var api: OnvoAPI?
    @ObservationIgnored private var engagement: EngagementStore?
    @ObservationIgnored private var listener: Task<Void, Never>?
    /// Reports leave in the order in which they happened.
    @ObservationIgnored private var reports: Task<Void, Never>?

    init() {
        forYou = PostListModel(.home) { _ in PageSource { _ in throw CancellationError() } }
    }

    deinit { listener?.cancel() }

    func list(_ feed: Feed) -> PostListModel {
        switch feed {
        case .forYou: forYou
        case .games: games
        case .following: following
        }
    }

    func connect(api: OnvoAPI, engagement: EngagementStore, changes: PostChanges?) {
        guard self.api == nil else { return }
        self.api = api
        self.engagement = engagement
        for feed in Feed.allCases {
            visits[feed] = FeedVisits { [weak self] in self?.report($0) }
        }
        for list in [forYou, games, following, latest] { list.connect(api: api, engagement: engagement, changes: changes) }
        guard let changes else { return }
        let updates = changes.updates()
        listener = Task { [weak self] in
            for await case .created(let id) in updates { await self?.fetch(id, changes) }
        }
    }

    // MARK: Loading

    func load(_ feed: Feed) async {
        if feed == .games { return await games.load() }
        if feed == .following {
            if followsChanged, following.list.hasAnswer { return await reloadFollowing() }
            return await following.load()
        }
        guard case .idle = forYou.list.phase, let source = ranking(), let api else { return await forYou.load() }
        let saved = api.feed.homeSource().cached
        await forYou.change { _ in source.pages(cached: saved) }
    }

    /// A pull, or a tap on the tab at the top. It runs on its own: the page redraws meanwhile, and
    /// SwiftUI may cancel the pull with it. Several wishes at once share one new ranking.
    func refresh(_ feed: Feed) async {
        let work = refreshing[feed] ?? Task {
            await renew(feed)
            refreshing[feed] = nil
        }
        refreshing[feed] = work
        await work.value
    }

    private func renew(_ feed: Feed) async {
        newPosts.remove(feed)
        if feed == .games { return await games.refresh() }
        guard feed == .forYou else { return await reloadFollowing() }
        waiting = nil
        guard forYou.list.hasAnswer, let source = ranking() else { return await load(.forYou) }
        do {
            let page = try await source.first(refresh: true)
            await forYou.change { _ in source.pages(startingWith: page) }
        } catch {
            // The old rows are still there, and the page says so when the phone is offline.
            if NetworkStatus.shared.isOnline { PostFailure.show(error) }
        }
    }

    private func reloadFollowing() async {
        // After an unfollow the older pages are wrong too, so nothing of them may stay.
        if followsChanged, following.list.hasAnswer {
            followsChanged = false
            await following.change { $0.feed.followingSource() }
        } else {
            await following.refresh()
        }
    }

    /// A new ranking on the server. Each of its pages tells the app about the newest likes at
    /// the moment it was asked for, not when somebody gets to see it.
    private func ranking() -> HomeFeedSource? {
        guard let api, let engagement else { return nil }
        return HomeFeedSource { cursor, refresh in
            let start = Date()
            let page = try await api.feed.home(cursor: cursor, refresh: refresh)
            await engagement.adopt(page.items, requestedAt: start)
            await engagement.threads.remember(page.items)
            return page
        }
    }

    func loadSuggestions() async {
        guard let people = try? await api?.users.suggested(limit: 12) else { return }
        suggested = people.isEmpty ? nil : SuggestedPeople(people: people, isSimilar: false)
    }

    /// An own post that was published elsewhere, by somebody who knows only its ID.
    private func fetch(_ id: String, _ changes: PostChanges) async {
        guard let page = try? await api?.posts.threadPage(postId: id),
              let post = page.items.first(where: { $0.isRoot == true }) else { return }
        changes.post(.arrived(post))
    }

    // MARK: Coming back

    func appLeft() {
        leftAt = leftAt ?? Date()
        visits.values.forEach { $0.isWatched = false }
        flushReports()
    }

    func appCameBack(to feed: Feed) async {
        guard let leftAt else { return }
        // Now, not at the end: the person can leave again while this loads.
        self.leftAt = nil
        guard Date().timeIntervalSince(leftAt) >= 300, list(feed).list.hasAnswer else { return }
        if isAtTop[feed] ?? true { return await refresh(feed) }
        await lookForNewPosts(feed)
    }

    /// Somebody is reading further down, so nothing moves. The new page waits behind a button.
    private func lookForNewPosts(_ feed: Feed) async {
        let first: Message?
        if feed == .forYou {
            guard let source = ranking(), let page = try? await source.first(refresh: true) else { return }
            waiting = (source, page)
            first = page.items.first
        } else {
            first = try? await (feed == .games ? api?.feed.games() : api?.feed.following())?.items.first
        }
        guard let first else { return }
        let rows = list(feed).list.items
        let reached = rows.lastIndex { visits[feed]?.isVisible($0.id) ?? false } ?? 0
        if !rows.prefix(reached + 1).contains(where: { $0.postId == first.postId }) { newPosts.insert(feed) }
    }

    func showNewPosts(_ feed: Feed) async {
        newPosts.remove(feed)
        if feed == .forYou, let waiting {
            self.waiting = nil
            await forYou.change { _ in waiting.source.pages(startingWith: waiting.page) }
        } else {
            await refresh(feed)
        }
    }

    /// Somebody was followed, unfollowed or blocked.
    func relationshipsChanged(current: Feed) async {
        followsChanged = true
        // Somebody in the middle of the list keeps their place until they come back to it.
        if current == .following, isAtTop[.following] ?? true { await reloadFollowing() }
    }

    // MARK: Reports

    private func report(_ event: FeedVisits.Event) {
        chain { events in
            switch event {
            case .impression(let id): await events.impression(id)
            case .dwell(let id, let milliseconds): await events.dwell(id, milliseconds: milliseconds)
            }
        }
    }

    /// The system gives an app that leaves a few more seconds when it asks.
    private func flushReports() {
        let application = UIApplication.shared
        var assertion = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard assertion != .invalid else { return }
            application.endBackgroundTask(assertion)
            assertion = .invalid
        }
        assertion = application.beginBackgroundTask(withName: "feed-events") { end() }
        chain { events in
            await events.flush()
            await MainActor.run { end() }
        }
    }

    private func chain(_ work: @escaping @Sendable (FeedEventReporter) async -> Void) {
        guard let events = engagement?.events else { return }
        reports = Task { [reports] in
            await reports?.value
            await work(events)
        }
    }
}

extension PagedList {
    /// There are rows, or the certainty that there are none.
    var hasAnswer: Bool {
        if case .loaded = phase { return true }
        return false
    }
}
