import Foundation
import Observation

/// The last words this account searched games with. They stay on the device.
@MainActor @Observable
final class RecentSearches {
    static let limit = 8
    private static let key = "onvo_game_searches"

    private struct Stored: Codable {
        let account: String
        let words: [String]
    }

    private(set) var words: [String]
    @ObservationIgnored private let account: String
    @ObservationIgnored private let defaults: UserDefaults

    /// - Parameter account: nil for a guest. Words of another account are erased, not kept for later.
    init(account: String?, defaults: UserDefaults = .standard) {
        self.account = account ?? "guest"
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        words = stored?.account == self.account ? stored?.words ?? [] : []
        if let stored, stored.account != self.account { Self.erase(defaults) }
    }

    func remember(_ text: String) {
        let text = text.trimmed(to: GameLimits.search)
        guard !text.isEmpty else { return }
        words.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        words.insert(text, at: 0)
        words = Array(words.prefix(Self.limit))
        store()
    }

    func remove(_ word: String) {
        words.removeAll { $0 == word }
        store()
    }

    func clear() {
        words = []
        Self.erase(defaults)
    }

    /// Also for signing out.
    static func erase(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    private func store() {
        guard !words.isEmpty else { return Self.erase(defaults) }
        defaults.set(try? JSONEncoder().encode(Stored(account: account, words: words)), forKey: Self.key)
    }
}
