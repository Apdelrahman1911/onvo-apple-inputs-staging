import Foundation

/// The door in front of every story request.
///
/// All story calls of one address share a budget of twenty in ten seconds, and a family can sit
/// behind one address. What a person taps goes out at once. Everything they did not ask for
/// waits its turn here.
@MainActor
final class StoryRequests {
    enum Rules {
        static let quiet = 8
        static let window = Duration.seconds(10)
        static let longestRest = Duration.seconds(60)
        static let secondTry = Duration.seconds(10)
    }

    private let sleep: Sleep
    private var free = Rules.quiet
    private var refusals = 0
    private var isResting = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(sleep: @escaping Sleep = Pause.real) { self.sleep = sleep }

    /// Views, the tray, and news for an open sheet.
    func quiet<Answer>(_ send: () async throws -> Answer) async throws -> Answer {
        await turn()
        do {
            try Task.checkCancellation()
        } catch {
            free += 1
            wakeNext()
            throw error
        }
        after(Rules.window) { $0.free += 1 }
        do {
            let answer = try await send()
            refusals = 0
            return answer
        } catch let error as APIError where error.httpStatus == 429 {
            rest()
            throw error
        }
    }

    /// Something a person waits for. Too many requests are nobody's fault here, so it gets a
    /// second chance before anybody hears of it.
    /// - Parameter isFinal: a refusal that waiting does not change.
    func tapped<Answer>(isFinal: (APIError) -> Bool = { _ in false },
                        _ send: () async throws -> Answer) async throws -> Answer {
        do {
            return try await send()
        } catch let error as APIError where error.httpStatus == 429 && !isFinal(error) {
            rest()
            try await sleep(Rules.secondTry)
            return try await send()
        }
    }

    // MARK: Turns

    private func turn() async {
        if free > 0, !isResting, waiting.isEmpty {
            free -= 1
        } else {
            // Whoever wakes this up has taken the turn for it already.
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    private func wakeNext() {
        while free > 0, !isResting, !waiting.isEmpty {
            free -= 1
            waiting.removeFirst().resume()
        }
    }

    private func rest() {
        guard !isResting else { return }
        refusals += 1
        isResting = true
        after(min(Rules.window * refusals, Rules.longestRest)) { $0.isResting = false }
    }

    private func after(_ pause: Duration, _ change: @escaping @MainActor (StoryRequests) -> Void) {
        Task { [weak self, sleep] in
            try? await sleep(pause)
            guard let self else { return }
            change(self)
            self.wakeNext()
        }
    }
}
