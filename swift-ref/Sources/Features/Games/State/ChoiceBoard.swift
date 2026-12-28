import Foundation
import Observation

/// One kind of choice, such as "saved", for all games. Every tap shows at once, and only the
/// last state of a burst is sent (see `SettledChange`).
@MainActor @Observable
final class ChoiceBoard<Value: Equatable & Sendable> {
    /// What this person chose since the login. It wins over what a card was loaded with.
    private(set) var shown: [String: Value] = [:]
    /// Counts choices that reached the server, for lists that have to be read again.
    private(set) var stored = 0

    @ObservationIgnored private var changes: [String: SettledChange<Value>] = [:]
    /// The server has confirmed something, so its last answer is newer than any loaded card.
    @ObservationIgnored private var answered: Set<String> = []
    @ObservationIgnored private var errors: [String: any Error] = [:]
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private let send: (_ key: String, _ value: Value) async throws -> Void

    init(sleep: @escaping Sleep = Pause.real, send: @escaping (_ key: String, _ value: Value) async throws -> Void) {
        self.sleep = sleep
        self.send = send
    }

    /// Returns after the change is stored, or gives the reason why it was taken back.
    ///
    /// - Parameter loaded: what the card says, when nothing was chosen before.
    func set(_ value: Value, for key: String, loaded: Value) async -> (any Error)? {
        let change = changes[key] ?? SettledChange(loaded, sleep: sleep) { [weak self, send] in
            try await send(key, $0)
            self?.answered.insert(key)
            self?.stored += 1
        } failed: { [weak self] confirmed, error in
            self?.takeBack(key, to: confirmed, error)
        }
        changes[key] = change
        if !change.isBusy { errors[key] = nil }
        shown.updateValue(value, forKey: key)
        change.change(to: value)
        await change.finish()
        settled(key, change)
        return errors[key]
    }

    /// While the server has stored nothing, the card knows best: it may be loaded again and say
    /// something else by the next tap.
    private func settled(_ key: String, _ change: SettledChange<Value>) {
        guard !change.isBusy, changes[key] === change, !answered.contains(key) else { return }
        changes[key] = nil
        shown[key] = nil
    }

    private func takeBack(_ key: String, to confirmed: Value, _ error: any Error) {
        errors[key] = error
        if answered.contains(key) {
            shown.updateValue(confirmed, forKey: key)
        } else {
            shown.removeValue(forKey: key)
        }
    }
}
