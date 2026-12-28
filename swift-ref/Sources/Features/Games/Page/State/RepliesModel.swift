import Foundation
import Observation

/// The conversation below a game: comments, the threads under them, and what the member writes.
@MainActor @Observable
final class RepliesModel {
    typealias List = PagedList<GameComment>

    /// Something to say outside of the composer.
    enum Notice {
        case gone
        case likeFailed(any Error)
        case deleteFailed(any Error)
    }

    /// Why a text is still in the composer.
    enum Problem {
        case parentGone
        case failed(any Error)
    }

    let game: String
    let list: List
    /// Who is looking. Nil until the first answer.
    private(set) var viewer: GameDiscussion.Viewer?
    /// The comments on screen are the server's, or will not come for now.
    var hasAnswered: Bool {
        switch list.phase {
        case .idle, .loading: false
        case .loaded: !list.isRefreshing
        case .failed: true
        }
    }

    // The composer
    var draft = ""
    var replyingTo: GameComment?
    private(set) var isSending = false
    private(set) var problem: Problem?

    private var threads: [String: List] = [:]
    private var openThreads: Set<String> = []
    private var likes: [String: Bool] = [:]

    /// The member who writes. Set by the screen.
    @ObservationIgnored var author: Author?
    @ObservationIgnored var onNotice: (Notice) -> Void = { _ in }
    /// How many comments came or went, for the number on the page.
    @ObservationIgnored var onCount: (Int) -> Void = { _ in }
    /// The unfinished text, whenever it changes.
    @ObservationIgnored var onDraft: (ReplyDraft) -> Void = { _ in }

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private var likeChanges: [String: SettledChange<Bool>] = [:]
    @ObservationIgnored private var hasOpenedFirst = false
    /// A text whose answer is not there yet or got lost. It may be on the server.
    @ObservationIgnored private var doubt: ReplyDraft.Attempt?

    init(game: String, api: OnvoAPI) {
        self.game = game
        self.api = api
        let relay = ViewerRelay()
        list = PagedList(api.comments.source(game) { await relay.receive($0) })
        relay.onViewer = { [weak self] in self?.viewer = $0 }
    }

    /// Another person signed in on this page. What the last one saw says nothing about them.
    func forgetViewer() {
        viewer = nil
        likes = [:]
        likeChanges = [:]
    }

    // MARK: Reading

    func load() async {
        await list.load()
        await openFirstThread()
    }

    func refresh() async {
        await list.refresh()
        for id in openThreads { await threads[id]?.refresh() }
        await openFirstThread()
    }

    /// The newest comment shows its thread when that is a single reply. Decided once, so that
    /// nothing opens or closes under the reader later.
    private func openFirstThread() async {
        guard !hasOpenedFirst, let first = list.items.first else { return }
        hasOpenedFirst = true
        if first.replyCount == 1 { await open(first) }
    }

    /// The thread below a comment while it is open.
    func thread(of comment: GameComment) -> List? {
        openThreads.contains(comment.id) ? threads[comment.id] : nil
    }

    func toggleThread(of comment: GameComment) async {
        if openThreads.remove(comment.id) == nil { await open(comment) }
    }

    private func open(_ comment: GameComment) async {
        let thread = threads[comment.id] ?? PagedList(api.comments.source(game, parent: comment.id))
        threads[comment.id] = thread
        openThreads.insert(comment.id)
        await thread.load()
    }

    /// The top comment that holds this one, as far as it is loaded.
    func topComment(holding id: String) -> GameComment? {
        list.items.first { $0.id == id } ?? parent(of: id)
    }

    private func parent(of id: String) -> GameComment? {
        guard let thread = threads.first(where: { $0.value.items.contains { $0.id == id } }) else { return nil }
        return list.items.first { $0.id == thread.key }
    }

    // MARK: Likes

    /// A comment with the taps the server may not know yet.
    func shown(_ comment: GameComment) -> GameComment {
        guard let isLiked = likes[comment.id] else { return comment }
        var comment = comment
        comment.setLiked(isLiked)
        return comment
    }

    func toggleLike(_ comment: GameComment) {
        let id = comment.id
        let change = likeChanges[id] ?? SettledChange(comment.liked) { [api, game] in
            try await api.comments.setLiked($0, comment: id, game: game)
        } failed: { [weak self] confirmed, error in
            guard let self else { return }
            likes[id] = confirmed
            if Self.isMissing(error) { forget(id) } else { onNotice(.likeFailed(error)) }
        }
        likeChanges[id] = change
        change.change(to: !change.wanted)
        likes[id] = change.wanted
    }

    // MARK: Deleting

    func delete(_ comment: GameComment) async {
        do {
            try await api.comments.delete(comment.id, game: game)
            remove(comment.id)
        } catch {
            if Self.isMissing(error) { forget(comment.id) } else { onNotice(.deleteFailed(error)) }
        }
    }

    /// Somebody else deleted it.
    func forget(_ id: String) {
        remove(id)
        onNotice(.gone)
    }

    private func remove(_ id: String) {
        if replyingTo?.id == id {
            replyingTo = nil
            keepDraft()
        }
        if let comment = list.items.first(where: { $0.id == id }) {
            list.remove(id: id)
            threads[id] = nil
            openThreads.remove(id)
            onCount(-1 - comment.replyCount)
        } else if var parent = parent(of: id) {
            threads[parent.id]?.remove(id: id)
            parent.replyCount = max(0, parent.replyCount - 1)
            list.replace(parent)
            onCount(-1)
        }
    }

    // MARK: Writing

    var charactersLeft: Int {
        GameLimits.comment - draft.trimmingCharacters(in: .whitespacesAndNewlines).apiLength
    }
    var canSend: Bool { !isSending && draft.fits(GameLimits.comment) }

    func edited() {
        problem = nil
        keepDraft()
    }

    func keepDraft() { onDraft(ReplyDraft(text: draft, parent: replyingTo, doubt: doubt)) }

    /// Goes on with what was written elsewhere or before.
    func restore(_ saved: ReplyDraft) {
        guard !isSending else { return }
        if draft != saved.text { draft = saved.text }
        if replyingTo?.id != saved.parent?.id { replyingTo = saved.parent }
        doubt = saved.doubt
    }

    private enum Search { case found(String), absent, unknown }

    /// The text stays in the field until the server has it. True when it does.
    @discardableResult
    func send() async -> Bool {
        guard canSend else { return false }
        isSending = true
        defer { isSending = false }
        problem = nil
        let text = draft.trimmed(to: GameLimits.comment)
        let parent = replyingTo

        // The last try may have arrived after all. A second request would post it twice.
        if let doubt, doubt.text == text, doubt.parent == parent?.id {
            switch await search(for: doubt) {
            case .found(let id):
                await sent(id, text, to: parent)
                return true
            case .unknown:
                problem = .failed(APIError(httpStatus: 0, rawCode: "network_error", message: ""))
                return false
            case .absent: break
            }
        }

        let attempt = ReplyDraft.Attempt(text: text, parent: parent?.id, newest: newestID)
        // Known from the start: the person may leave and come back before the answer.
        doubt = attempt
        keepDraft()
        do {
            await sent(try await api.comments.add(text, game: game, parent: parent?.id), text, to: parent)
            return true
        } catch {
            if Self.isMissing(error), let parent {
                doubt = nil
                // The composer says why, so no other message is needed.
                remove(parent.id)
                keepDraft()
                problem = .parentGone
                return false
            }
            if !Self.mayHaveArrived(error) {
                doubt = nil
                keepDraft()
            } else if case .found(let id) = await search(for: attempt) {
                await sent(id, text, to: parent)
                return true
            }
            problem = .failed(error)
            return false
        }
    }

    private func sent(_ id: String, _ text: String, to parent: GameComment?) async {
        doubt = nil
        draft = ""
        replyingTo = nil
        keepDraft()
        onCount(1)
        let comment = author.map { GameComment(id: id, body: text, author: $0, stars: viewer?.rating) }
        if let parent {
            if var row = list.items.first(where: { $0.id == parent.id }) {
                row.replyCount += 1
                list.replace(row)
            }
            await open(parent)
            // Threads are oldest first. A thread that was just loaded has it already.
            if let comment, let thread = threads[parent.id], !thread.items.contains(where: { $0.id == id }) {
                thread.insert(comment, at: thread.items.count)
            }
        } else if let comment {
            list.insert(comment)
        } else {
            await list.refresh()
        }
    }

    private var newestID: Int {
        (list.items + threads.values.flatMap(\.items)).compactMap { Int($0.id) }.max() ?? 0
    }

    private func search(for attempt: ReplyDraft.Attempt) async -> Search {
        var offset = 0
        // New comments are on the first page. A thread is oldest first, so there it is the last one.
        for _ in 0..<(attempt.parent == nil ? 1 : 6) {
            guard let page = try? await api.comments.list(game, parent: attempt.parent, limit: 50, offset: offset).page
            else { return .unknown }
            let own = page.items.first {
                $0.mine && (Int($0.id) ?? 0) > attempt.newest
                    && $0.body.trimmingCharacters(in: .whitespacesAndNewlines) == attempt.text
            }
            if let own { return .found(own.id) }
            guard page.hasMore else { break }
            offset += page.items.count
        }
        return .absent
    }

    private static func isMissing(_ error: any Error) -> Bool { (error as? APIError)?.httpStatus == 404 }

    /// No answer, one that can not be read, or a proxy that gave up waiting.
    private static func mayHaveArrived(_ error: any Error) -> Bool {
        guard let status = (error as? APIError)?.httpStatus else { return true }
        return status == 0 || status >= 500
    }
}

/// A reply that is not sent yet.
struct ReplyDraft: Sendable {
    struct Attempt: Sendable {
        let text: String
        let parent: String?
        /// The newest comment before the tap. IDs grow, and clocks of phones are wrong.
        let newest: Int
    }

    var text = ""
    var parent: GameComment?
    /// The last try to send it, while nobody knows whether it arrived.
    var doubt: Attempt?
}

/// Every page of comments also says who is looking. The list exists before its model does.
@MainActor
private final class ViewerRelay {
    var onViewer: (GameDiscussion.Viewer) -> Void = { _ in }
    nonisolated init() {}
    func receive(_ viewer: GameDiscussion.Viewer) { onViewer(viewer) }
}
