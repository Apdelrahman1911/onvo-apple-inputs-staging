import Foundation
import Observation

/// A comment that the server does not have yet.
struct PendingComment: Identifiable, Equatable {
    let id = UUID()
    let body: String
    let parentID: String?
    let isAnonymous: Bool
    let madeAt: Date
    var hasFailed = false
}

/// The comments below one story, the field under them, and what is still on its way.
@MainActor @Observable
final class StoryCommentsModel {
    enum Problem: Equatable { case parentGone, tooFast }

    let storyID: String
    private(set) var comments: LoadState<[StoryComment]> = .idle
    private(set) var pending: [PendingComment] = []
    /// The story has ended. Nothing can be added any more.
    private(set) var isClosed = false
    private(set) var problem: Problem?

    var draft = "" { didSet { if draft != oldValue, !draft.isEmpty { problem = nil } } }
    var target: StoryComment?
    /// Every visit starts with the own name.
    var isAnonymous = false

    @ObservationIgnored private let me: String?
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let requests: StoryRequests
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private var likes: [String: SettledChange<Bool>] = [:]
    @ObservationIgnored private var sending: Task<Void, Never>?

    /// - Parameter isClosed: the story has ended. Its author can still read what people wrote.
    init(storyID: String, me: String?, isClosed: Bool = false, api: OnvoAPI, requests: StoryRequests, sleep: @escaping Sleep = Pause.real) {
        self.storyID = storyID
        self.me = me
        self.isClosed = isClosed
        self.api = api
        self.requests = requests
        self.sleep = sleep
    }

    // MARK: Reading

    var count: Int { (comments.value ?? []).reduce(0) { $0 + 1 + $1.replies.count } }
    var charactersLeft: Int { StoryComment.maxLength - text.apiLength }
    var canSend: Bool { !isClosed && !text.isEmpty && charactersLeft >= 0 }
    private var text: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    func pending(below parent: String?) -> [PendingComment] { pending.filter { $0.parentID == parent } }

    func load(quietly: Bool = false) async {
        comments.begin()
        let ask = { [api, storyID] in try await api.stories.comments(storyId: storyID) }
        do {
            show(try await quietly ? requests.quiet(ask) : requests.tapped(ask))
        } catch {
            if (error as? APIError)?.httpStatus == 404 { isClosed = true }
            comments.finish(.failure(error))
        }
    }

    private func show(_ rows: [StoryComment]) {
        comments = .loaded(rows.sorted { $0.createdAt < $1.createdAt }.map { row in
            var row = merged(row)
            row.replies = row.replies.sorted { $0.createdAt < $1.createdAt }.map(merged)
            return row
        })
    }

    /// A like that is still on its way wins over an answer that does not know it.
    private func merged(_ row: StoryComment) -> StoryComment {
        guard let like = likes[row.id], like.isBusy else { return row }
        var row = row
        row.like(like.wanted)
        return row
    }

    // MARK: Writing

    func send() {
        guard canSend else { return }
        pending.append(PendingComment(body: text, parentID: target?.id, isAnonymous: isAnonymous, madeAt: Date()))
        draft = ""
        target = nil
        work()
    }

    func retry(_ comment: PendingComment) {
        guard let index = pending.firstIndex(where: { $0.id == comment.id }) else { return }
        pending[index].hasFailed = false
        work()
    }

    func discard(_ comment: PendingComment) { pending.removeAll { $0.id == comment.id } }

    /// One after the other, so that they stand in the order in which they were written.
    private func work() {
        guard sending == nil else { return }
        sending = Task {
            while let next = pending.first(where: { !$0.hasFailed }), !isClosed { await deliver(next) }
            sending = nil
        }
    }

    private func deliver(_ comment: PendingComment) async {
        do {
            let saved = try await requests.tapped {
                try await api.stories.addComment(storyId: storyID, body: comment.body, parentCommentId: comment.parentID,
                                                 isAnonymous: comment.isAnonymous)
            }
            discard(comment)
            insert(saved, below: comment.parentID)
        } catch let error as APIError {
            switch error.httpStatus {
            case 404:
                isClosed = true
                fail(comment)
            case 400 where comment.parentID != nil:
                discard(comment)
                // The words stay, as a comment on the story itself.
                draft = [comment.body, draft].filter { !$0.isEmpty }.joined(separator: "\n")
                target = nil
                problem = .parentGone
                await load()
            case 0, 500...:
                // It may have arrived. Looking first keeps it from standing there twice.
                await load()
                if hasArrived(comment) { discard(comment) } else { fail(comment) }
            default:
                fail(comment)
                if error.httpStatus == 429 { problem = .tooFast }
            }
        } catch {
            fail(comment)
        }
    }

    private func fail(_ comment: PendingComment) {
        guard let index = pending.firstIndex(where: { $0.id == comment.id }) else { return }
        pending[index].hasFailed = true
    }

    private func insert(_ saved: StoryComment, below parent: String?) {
        var rows = comments.value ?? []
        if let parent, let index = rows.firstIndex(where: { $0.id == parent }) {
            if !rows[index].replies.contains(where: { $0.id == saved.id }) { rows[index].replies.append(saved) }
        } else if !rows.contains(where: { $0.id == saved.id }) {
            rows.append(saved)
        }
        comments = .loaded(rows)
    }

    private func hasArrived(_ comment: PendingComment) -> Bool {
        let rows = comments.value ?? []
        let place = comment.parentID.map { parent in rows.first { $0.id == parent }?.replies ?? [] } ?? rows
        return place.contains { row in
            row.body == comment.body && row.isAnonymous == comment.isAnonymous && (row.isAnonymous || row.author.id == me)
                // Clocks of phones and servers are never quite the same.
                && (RelativeTime.date(from: row.createdAt) ?? .distantPast) > comment.madeAt.addingTimeInterval(-20)
        }
    }

    // MARK: Likes

    func setLiked(_ liked: Bool, _ comment: StoryComment, failed: @escaping (any Error) -> Void) {
        let id = comment.id
        let known = likes[id].flatMap { $0.isBusy || $0.confirmed == comment.liked ? $0 : nil }
        let change = known ?? SettledChange(comment.liked, sleep: sleep) { [api, requests] liked in
            _ = try await requests.tapped { try await api.stories.setCommentLiked(liked, commentId: id) }
        } failed: { [weak self] confirmed, error in
            self?.edit(id) { $0.like(confirmed) }
            failed(error)
        }
        likes[id] = change
        edit(id) { $0.like(liked) }
        change.change(to: liked)
    }

    private func edit(_ id: String, _ change: (inout StoryComment) -> Void) {
        guard var rows = comments.value else { return }
        for index in rows.indices {
            if rows[index].id == id { change(&rows[index]) }
            for reply in rows[index].replies.indices where rows[index].replies[reply].id == id { change(&rows[index].replies[reply]) }
        }
        comments = .loaded(rows)
    }
}

private extension StoryComment {
    mutating func like(_ on: Bool) {
        guard on != liked else { return }
        liked = on
        likes = max(0, likes + (on ? 1 : -1))
    }
}
