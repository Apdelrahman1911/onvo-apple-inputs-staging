import Foundation
import Observation

/// Chats, groups and questions of one login. The list, its folders, an open question and the
/// sheets that look for people all read from here, so an archived question is gone everywhere.
///
/// Get it with `model.inbox`.
@MainActor @Observable
final class InboxModel {
    /// The paged lists behind the chips and folders.
    enum Source {
        case direct, groups, questions, directGames, groupGames, archive, sent
        /// About one game.
        case feedback(String)

        /// What the live connection calls a change of it.
        var topic: AccountTopics {
            switch self {
            case .direct, .directGames, .feedback: .directMessages
            case .groups, .groupGames: .groups
            case .questions, .archive, .sent: .questions
            }
        }
    }

    /// What is on screen.
    enum Place: Hashable {
        case filter(InboxFilter)
        case folder(AppLink.InboxShelf)

        var sources: [Source] {
            switch self {
            case .filter(.all): [.direct, .groups, .questions]
            case .filter(.chats): [.direct, .groups]
            case .filter(.anonymous): [.questions]
            case .filter(.groups): [.groups]
            case .filter(.games): [.directGames, .groupGames]
            case .filter(.feedback(let tag)): [.feedback(tag.game)]
            case .folder(.archive): [.archive]
            case .folder(.sent): [.sent]
            }
        }
    }

    let direct: PagedList<DirectChat>
    let groups: PagedList<GroupChat>
    let questions: PagedList<Message>
    let directGames: PagedList<DirectChat>
    let groupGames: PagedList<GroupChat>
    /// The games that players sent feedback about, for the chips above the list.
    private(set) var tags: [MessageTagCount] = []
    @ObservationIgnored private var feedback: [String: PagedList<DirectChat>] = [:]
    let archive: PagedList<Message>
    let sent: PagedList<Message>

    /// Answers that are not published yet.
    let drafts: AnswerDrafts

    /// Questions whose screen was open. Their rows lose the dot before the server says so.
    var opened: Set<String> = []
    /// Counts rows that were put away or brought back here. Lists animate these, and not every read.
    private(set) var moves = 0
    /// Anonymous senders that were blocked or unblocked here, by their key.
    var blockedSenders: [String: Bool] = [:]

    @ObservationIgnored let api: OnvoAPI
    /// The account may be known later than the login, when the app starts without a network.
    @ObservationIgnored private let account: () -> String?
    @ObservationIgnored private var dates: [String: Date] = [:]

    var me: String? { account() }

    init(api: OnvoAPI, account: @escaping () -> String?) {
        self.api = api
        self.account = account
        direct = PagedList(api.direct.listSource())
        groups = PagedList(api.groups.listSource())
        questions = PagedList(api.questions.inboxSource())
        directGames = PagedList(api.direct.listSource(onlyGames: true))
        groupGames = PagedList(api.groups.listSource(onlyGames: true))
        archive = PagedList(api.questions.inboxSource(archived: true))
        sent = PagedList(api.questions.sentSource())
        drafts = AnswerDrafts(owner: TokenStore().account)
    }

    // MARK: Rows

    func rows(_ place: Place) -> [InboxEntry] { InboxMerger.rows(slices(place)) }

    func slices(_ place: Place) -> [InboxSlice] {
        place.sources.map { source in
            switch source {
            case .direct: slice(direct) { InboxEntry($0) }
            case .groups: slice(groups) { InboxEntry($0) }
            case .directGames: slice(directGames) { InboxEntry($0, isShare: true) }
            case .groupGames: slice(groupGames) { InboxEntry($0, isShare: true) }
            case .feedback(let game): slice(feedback(about: game)) { InboxEntry($0, isShare: true) }
            case .questions:
                slice(questions, isShown: { place != .filter(.anonymous) || $0.isAnonymous }) {
                    InboxEntry(question: $0, date: date(of: $0))
                }
            case .archive: slice(archive) { InboxEntry(question: $0, date: date(of: $0)) }
            case .sent: slice(sent) { InboxEntry(sent: $0, date: date(of: $0)) }
            }
        }
    }

    /// The first page of everything is here, and there is nothing in it.
    var hasNothing: Bool {
        slices(.filter(.all)).allSatisfy { $0.entries.isEmpty && $0.health == .ready && !$0.hasMore }
    }

    private func slice<Item>(_ list: PagedList<Item>, isShown: (Item) -> Bool = { _ in true },
                             _ entry: (Item) -> InboxEntry) -> InboxSlice {
        InboxSlice(entries: list.items.filter(isShown).map(entry), health: list.health, hasMore: list.hasMore,
                   oldest: list.items.last.map { entry($0).date })
    }

    /// Reading a date is slow enough to do it once per question.
    private func date(of message: Message) -> Date {
        if let known = dates[message.id] { return known }
        let date = RelativeTime.date(from: message.createdAt) ?? .distantPast
        dates[message.id] = date
        return date
    }

    /// Call it together with the change, so that both are drawn in one step.
    func rowsMove() { moves += 1 }

    func isUnread(_ question: Message) -> Bool { !question.isSeen && !opened.contains(question.id) }

    // MARK: Loading

    /// Call when a place comes on screen. Rows that are there stay while newer ones load.
    func show(_ place: Place) async {
        await each(place.sources) { list in
            if list.health == .waiting { await list.load() } else { await list.refresh() }
        }
    }

    /// Reads again what changed, as far as it is on screen. Other places read when they appear.
    func refresh(_ topics: AccountTopics, in place: Place) async {
        await each(place.sources.filter { !topics.isDisjoint(with: $0.topic) }) { await $0.refresh() }
    }

    func refresh(_ place: Place) async {
        await each(place.sources) { await $0.refresh() }
    }

    /// Loads further back until new rows show up. A chip that shows few of the loaded rows
    /// may need several pages, but never more than three at once.
    func loadMore(_ place: Place) async {
        let before = rows(place).count
        for _ in 0..<3 {
            let behind = InboxMerger.lagging(slices(place)).map { place.sources[$0] }
            guard !behind.isEmpty else { break }
            await each(behind) { await $0.loadMore() }
            if rows(place).count >= max(before + 1, 15) { break }
        }
    }

    /// Tries again what did not load, and leaves the rest alone.
    func retry(_ place: Place) async {
        await each(place.sources) { list in
            if list.needsNextPage { await list.loadMore() } else if list.hasProblem { await list.refresh() }
        }
    }

    func hasProblem(_ place: Place) -> Bool { place.sources.contains { list($0).hasProblem } }

    private func list(_ source: Source) -> any InboxSource {
        switch source {
        case .direct: direct
        case .groups: groups
        case .questions: questions
        case .directGames: directGames
        case .groupGames: groupGames
        case .feedback(let game): feedback(about: game)
        case .archive: archive
        case .sent: sent
        }
    }

    private func each(_ sources: [Source], _ work: @escaping @MainActor (any InboxSource) async -> Void) async {
        let tasks = sources.map { source in Task { await work(list(source)) } }
        for task in tasks { await task.value }
    }

    private func feedback(about game: String) -> PagedList<DirectChat> {
        if let list = feedback[game] { return list }
        let list = PagedList(api.direct.feedbackSource(game: game))
        feedback[game] = list
        return list
    }

    /// Their chat was deleted.
    func forgetFeedback(from person: String) {
        for list in feedback.values { list.items.filter { $0.peer.id == person }.forEach { list.remove(id: $0.id) } }
        Task { await loadTags() }
    }

    /// An older server has no tags, and then there are no chips for them.
    func loadTags() async {
        guard let found = try? await api.direct.tags(), found != tags else { return }
        tags = found
    }

    /// How many rows were read, shown or not.
    func readCount(_ place: Place) -> Int { place.sources.reduce(0) { $0 + list($1).count } }

    /// The people of the direct chats, the latest first and each one once.
    var recentPeople: [Author] {
        var seen = Set<String>()
        return direct.items.map(\.peer).filter { !$0.isGuest && seen.insert($0.id).inserted }
    }
}

/// What the lists have in common, whatever their rows are.
@MainActor
protocol InboxSource: AnyObject {
    var count: Int { get }
    var health: InboxSlice.Health { get }
    var hasProblem: Bool { get }
    /// The first page is there and the one after it failed.
    var needsNextPage: Bool { get }
    func load() async
    func refresh() async
    func loadMore() async
}

extension PagedList: InboxSource {
    var count: Int { items.count }

    var health: InboxSlice.Health {
        switch phase {
        case .idle, .loading: .waiting
        case .loaded: moreError == nil ? .ready : .failed
        case .failed: .failed
        }
    }

    var hasProblem: Bool { health == .failed || refreshError != nil }
    var needsNextPage: Bool { moreError != nil }
}
