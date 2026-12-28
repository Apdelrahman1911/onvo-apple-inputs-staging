import Foundation
import Observation

/// The notification lists, one for each chip, and everything that can be done with a row.
/// A change shows at once in all of them, and a failed one takes it back.
@MainActor @Observable
final class NotificationsModel {
    typealias List = PagedList<AppNotification>

    var filter = NotificationFilter.all {
        didSet { if !opened.contains(filter) { opened.append(filter) } }
    }
    /// The chips that were chosen, in that order. Their lists stay as they were left.
    private(set) var opened: [NotificationFilter] = [.all]
    /// Something new arrived while the reader was further down.
    private(set) var hasUpdates = false
    /// Counts requests to scroll the open list up.
    private(set) var scrollsUp = 0

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let queue: NoticeQueue
    @ObservationIgnored private let lists: [NotificationFilter: List]
    /// The lists whose first row is on screen.
    @ObservationIgnored private var atTop: Set<NotificationFilter> = []
    @ObservationIgnored private var lastChange = ContinuousClock.now - .seconds(60)

    init(api: OnvoAPI, queue: NoticeQueue? = nil) {
        let queue = queue ?? NoticeQueue()
        self.api = api
        self.queue = queue
        lists = Dictionary(uniqueKeysWithValues: NotificationFilter.chips.map {
            ($0, List(NoticeSource.pages($0, api: api, queue: queue)))
        })
    }

    func list(_ filter: NotificationFilter) -> List { lists[filter]! }

    var hasUnread: Bool { list(filter).items.contains { $0.state != .read } }

    // MARK: Reading

    func refresh(_ filter: NotificationFilter) async {
        hasUpdates = false
        await list(filter).refresh()
    }

    func top(_ filter: NotificationFilter, isVisible: Bool) {
        if isVisible { atTop.insert(filter) } else { atTop.remove(filter) }
    }

    /// The account changed on the server.
    /// - Parameter unseen: how many rows nobody has looked at yet.
    func changed(unseen: Int) async {
        // The server also reports what this screen has just done itself.
        if unseen == 0, ContinuousClock.now - lastChange < .seconds(5) { return }
        let list = list(filter)
        if atTop.contains(filter), list.items.count <= 30 {
            await refresh(filter)
        } else if unseen > 0 {
            hasUpdates = true
        }
    }

    func showUpdates() async {
        scrollsUp += 1
        await refresh(filter)
    }

    // MARK: Changes

    func markRead(_ notice: AppNotification) async throws {
        guard notice.state != .read else { return }
        lastChange = .now
        try await replace(notice.id, in: holding(notice.id)[...]) {
            try await self.queue.change(.read(notice.id)) { [api] in try await api.notifications.read(id: notice.id) }
        }
    }

    func markAllRead() async throws {
        lastChange = .now
        let before = lists.values.map { list in (list, list.items.filter { $0.state != .read }) }
        for (list, rows) in before { rows.forEach { list.replace($0.with(.read)) } }
        do {
            try await queue.change(.readAll) { [api] in try await api.notifications.readAll() }
        } catch {
            for (list, rows) in before {
                for row in rows where list.items.contains(where: { $0.id == row.id }) { list.replace(row) }
            }
            throw error
        }
    }

    func remove(_ notice: AppNotification) async throws {
        lastChange = .now
        try await remove(notice.id, from: holding(notice.id)[...]) {
            try await self.queue.change(.remove(notice.id)) { [api] in try await api.notifications.remove(id: notice.id) }
        }
    }

    /// It was answered in its row, and the server has taken it away already.
    func settled(_ notice: AppNotification) async {
        lastChange = .now
        try? await remove(notice.id, from: holding(notice.id)[...]) {}
    }

    func mute(post: String) async throws {
        try await queue.change(.mute(post)) { [api] in try await api.notifications.setMuted(true, targetId: post) }
    }

    private func holding(_ id: String) -> [List] {
        lists.values.filter { $0.items.contains { $0.id == id } }
    }

    /// One request inside the pending change of every list, so that they all share its end.
    private func replace(_ id: String, in lists: ArraySlice<List>, send: () async throws -> Void) async throws {
        guard let list = lists.first, let row = list.items.first(where: { $0.id == id }) else { return try await send() }
        try await list.replace(row.with(.read)) { try await replace(id, in: lists.dropFirst(), send: send) }
    }

    private func remove(_ id: String, from lists: ArraySlice<List>, send: () async throws -> Void) async throws {
        guard let list = lists.first else { return try await send() }
        try await list.remove(id: id) { try await remove(id, from: lists.dropFirst(), send: send) }
    }
}
