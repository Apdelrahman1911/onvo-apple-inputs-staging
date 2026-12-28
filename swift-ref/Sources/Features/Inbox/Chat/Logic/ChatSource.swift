import Foundation

/// Reads the pages of a chat. Direct chats and groups answer differently, and nothing above
/// this has to know.
struct ChatSource {
    struct Answer {
        var page: ChatHistory.Page
        var state: DirectThreadPage.State?
        var group: ChatGroup?
    }

    let chat: ChatID
    let api: OnvoAPI

    /// The chat as it was the last time.
    func saved() async -> Answer? {
        switch chat {
        case .direct(let id): await api.direct.cachedThread(id).map(Self.answer)
        case .group(let id): await api.groups.cachedThread(id).map(Self.answer)
        }
    }

    func page(cursor: String? = nil, anchor: String? = nil, limit: Int = 30) async throws -> Answer {
        switch chat {
        case .direct(let id): Self.answer(try await api.direct.thread(id, cursor: cursor, anchor: anchor, limit: limit))
        case .group(let id): Self.answer(try await api.groups.thread(id, cursor: cursor, anchor: anchor, limit: limit))
        }
    }

    private static func answer(_ page: DirectThreadPage) -> Answer {
        Answer(page: .init(items: page.items, cursor: page.nextCursor, hasMore: page.hasMore, revision: page.state?.revision),
               state: page.state)
    }

    private static func answer(_ page: GroupThreadPage) -> Answer {
        Answer(page: .init(items: page.items, cursor: page.nextCursor, hasMore: page.hasMore, revision: page.revision),
               group: page.group)
    }
}
