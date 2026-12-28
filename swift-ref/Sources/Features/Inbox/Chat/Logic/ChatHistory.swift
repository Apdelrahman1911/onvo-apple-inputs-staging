import Foundation

/// The messages of one chat that are loaded, oldest first, without holes.
///
/// Reading the newest page again must not throw away the older ones somebody scrolled to, and
/// must not keep old text on screen after an edit. The rules are the web client's.
struct ChatHistory: Equatable, Sendable {
    /// Newest message first, like the server sends it.
    struct Page: Equatable, Sendable {
        var items: [ChatMessage]
        var cursor: String?
        var hasMore: Bool
        /// Changes when a message is edited, unsent or gets a reaction.
        var revision: String?
    }

    private(set) var messages: [ChatMessage] = []
    private(set) var cursor: String?
    private(set) var hasMore = false
    private(set) var revision: String?

    var isEmpty: Bool { messages.isEmpty }

    /// Takes the newest page. False means that something in the older part may have changed:
    /// load the pages below it, down to `reaches`, and call `replace(with:)`.
    mutating func refresh(_ page: Page) -> Bool {
        guard page.hasMore, let oldest = page.items.last,
              let overlap = messages.firstIndex(where: { $0.id == oldest.id }), overlap > 0 else {
            // All there is, or a gap that nobody can fill from here, or nothing older loaded.
            replace(with: [page])
            return true
        }
        guard page.revision == revision else { return false }
        messages = Self.sorted(messages[..<overlap] + page.items.reversed())
        return true
    }

    /// The pages go back far enough to show everything that was loaded before.
    func reaches(_ pages: [Page]) -> Bool {
        guard let oldest = messages.first, let last = pages.last, last.hasMore else { return true }
        return pages.contains { $0.items.contains { $0.id == oldest.id } }
    }

    mutating func replace(with pages: [Page]) {
        guard let first = pages.first, let last = pages.last else { return }
        messages = Self.sorted(pages.reversed().flatMap { $0.items.reversed() })
        cursor = last.cursor
        hasMore = last.hasMore && last.cursor != nil
        revision = first.revision
    }

    /// Adds an older page. False when the history changed while it was on its way.
    mutating func add(older page: Page, after asked: String?, revision before: String?) -> Bool {
        guard asked == cursor, before == revision, page.revision == nil || page.revision == revision else { return false }
        messages = Self.sorted(page.items.reversed() + messages)
        cursor = page.cursor
        hasMore = page.hasMore && page.cursor != nil
        return true
    }

    mutating func update(_ id: String, _ edit: (inout ChatMessage) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        edit(&messages[index])
    }

    /// By time and not by ID: imported conversations have newer IDs than their messages.
    private static func sorted(_ messages: some Sequence<ChatMessage>) -> [ChatMessage] {
        var seen: Set<String> = []
        return messages.filter { seen.insert($0.id).inserted }.enumerated()
            .sorted { ($0.element.createdAt, $0.offset) < ($1.element.createdAt, $1.offset) }
            .map(\.element)
    }
}
