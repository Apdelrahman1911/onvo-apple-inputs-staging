import Foundation

/// Collects messages for the page and hands them over in batches, at most one per frame and
/// never a second one while the page still works on the first.
@MainActor
final class GameOutbox {
    /// A page this far behind gets the newest state instead of every step.
    static let mostMessages = 400
    static let mostBytes = 2 * 1024 * 1024

    /// Called when the page falls behind, and again when it has caught up.
    var onOverload: (Bool) -> Void = { _ in }

    /// Delivers one JSON array and returns when the page has taken it.
    private let deliver: @MainActor (String) async -> Void
    private let nextFrame: () async -> Void
    private var waiting: [String] = []
    private var bytes = 0
    private var pump: Task<Void, Never>?
    private var isOpen = false
    private var isOverloaded = false

    init(nextFrame: @escaping () async -> Void = { try? await Task.sleep(for: .milliseconds(16)) },
         deliver: @escaping @MainActor (String) async -> Void) {
        self.nextFrame = nextFrame
        self.deliver = deliver
    }

    /// The page is there. What was meant for an earlier one is already gone.
    func open() {
        isOpen = true
    }

    func close() {
        isOpen = false
        pump?.cancel()
        pump = nil
        waiting.removeAll()
        bytes = 0
        setOverloaded(false)
    }

    func add(_ message: String) {
        guard isOpen else { return }
        waiting.append(message)
        bytes += message.utf8.count
        if waiting.count > Self.mostMessages || bytes > Self.mostBytes { setOverloaded(true) }
        if pump == nil { pump = Task { await run() } }
    }

    private func run() async {
        while !Task.isCancelled, !waiting.isEmpty {
            let batch = "[" + waiting.joined(separator: ",") + "]"
            waiting.removeAll(keepingCapacity: true)
            bytes = 0
            let frame = Task { await nextFrame() }
            await deliver(batch)
            await frame.value
        }
        // A closed outbox may already have a new pump, which is not this one.
        guard !Task.isCancelled else { return }
        pump = nil
        setOverloaded(false)
    }

    private func setOverloaded(_ value: Bool) {
        guard isOverloaded != value else { return }
        isOverloaded = value
        onOverload(value)
    }
}
