/// What a room has to tell, on its way to the one reader of `RoomLink.events`.
///
/// Everything keeps its order. Only signals are limited: they may get lost anyway, and
/// sixteen moving players would otherwise fill the memory while a reader is held up.
final class RoomFeed: Sendable {
    static let maxWaiting = 1024

    private struct State {
        var arriving: [RoomEvent] = []
        /// Older than everything in `arriving`, the next one last, so that taking it is cheap.
        var leaving: [RoomEvent] = []
        var reader: CheckedContinuation<RoomEvent?, Never>?
        var isFinished = false

        mutating func next() -> RoomEvent? {
            if leaving.isEmpty {
                leaving = arriving.reversed()
                arriving = []
            }
            return leaving.popLast()
        }
    }

    private let state = Locked(State())

    func stream() -> AsyncStream<RoomEvent> {
        AsyncStream { await self.next() } onCancel: { self.abandon() }
    }

    func send(_ event: RoomEvent) {
        let reader = state.withLock { state -> CheckedContinuation<RoomEvent?, Never>? in
            guard !state.isFinished else { return nil }
            if let reader = state.reader {
                state.reader = nil
                return reader
            }
            if case .signal = event, state.arriving.count + state.leaving.count >= Self.maxWaiting { return nil }
            state.arriving.append(event)
            return nil
        }
        reader?.resume(returning: event)
    }

    /// What is waiting can still be read. Nothing follows it.
    func finish() {
        end { _ in }
    }

    /// The reader is gone, so nothing has to be kept for it.
    private func abandon() {
        end { state in
            state.arriving = []
            state.leaving = []
        }
    }

    private func end(_ update: (inout State) -> Void) {
        let reader = state.withLock { state in
            state.isFinished = true
            update(&state)
            defer { state.reader = nil }
            return state.reader
        }
        reader?.resume(returning: nil)
    }

    private func next() async -> RoomEvent? {
        await withCheckedContinuation { continuation in
            let answer = state.withLock { state -> RoomEvent?? in
                if let event = state.next() { return event }
                if state.isFinished { return .some(nil) }
                state.reader = continuation
                return nil
            }
            if let answer { continuation.resume(returning: answer) }
        }
    }
}
