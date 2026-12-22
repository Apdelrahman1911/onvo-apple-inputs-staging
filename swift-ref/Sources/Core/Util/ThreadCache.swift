import Foundation

/// Remember the correct answer ID when opening a legacy thread with no
/// root markers. Never render a post from this store before checking access.
@MainActor
final class ThreadCache {
    static let shared = ThreadCache()
    private init() {}

    private var store: [String: String] = [:]
    private var order: [String] = []
    private let limit = 80

    func put(_ thread: Thread) {
        let id = thread.postId
        guard !id.isEmpty, thread.answer.isRoot != false else { return }
        if store[id] == nil { order.append(id) }
        store[id] = thread.answer.id
        if order.count > limit {
            let dropped = order.removeFirst()
            store[dropped] = nil
        }
    }

    func clear() {
        store.removeAll()
        order.removeAll()
    }

    func remove(_ postId: String) {
        store[postId] = nil
        order.removeAll { $0 == postId }
    }

    func answerId(_ postId: String) -> String? { store[postId] }
}
