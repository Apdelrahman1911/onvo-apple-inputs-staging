import Foundation
import Observation

/// Words that keep a message away. The server replaces the whole list, so nothing can be added
/// before the list is known.
@MainActor @Observable
final class BlockedWords {
    enum Problem: Equatable { case short, duplicate, limit }

    static let limit = 200
    static let length = 2...60

    private(set) var state: LoadState<[String]> = .idle
    private(set) var isSaving = false
    @ObservationIgnored private let api: OnvoAPI
    /// An answer from before a change must not bring the old list back: the next word would be
    /// saved on top of it, and the ones in between would be lost.
    @ObservationIgnored private var revision = 0

    init(api: OnvoAPI) { self.api = api }

    var words: [String] { state.value ?? [] }
    var canEdit: Bool { state.value != nil && !isSaving }

    func load() async {
        guard !isSaving else { return }
        let asked = revision
        state.begin()
        do {
            let words = try await api.settings.blockedWords()
            if asked == revision { state.finish(.success(words)) }
        } catch {
            if asked == revision { state.finish(.failure(error)) }
        }
    }

    /// What a typed or pasted text adds. A pasted list may repeat words that are there already.
    static func reading(_ text: String, into words: [String]) -> Result<[String], Problem> {
        let parts = text.split(whereSeparator: { ",،;\n\r\t".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let long = parts.map { String($0.prefix(length.upperBound)) }.filter { $0.count >= length.lowerBound }
        guard !long.isEmpty else { return .failure(.short) }
        var known = Set(words.map { $0.lowercased() })
        let new = long.filter { known.insert($0.lowercased()).inserted }
        guard !new.isEmpty else { return .failure(.duplicate) }
        return words.count + new.count > limit ? .failure(.limit) : .success(words + new)
    }

    /// Nil when it was added. While nothing can be added it counts as cancelled.
    func add(_ text: String) async throws -> Problem? {
        guard canEdit else { throw CancellationError() }
        switch Self.reading(text, into: words) {
        case .failure(let problem): return problem
        case .success(let next):
            try await save(next)
            return nil
        }
    }

    func remove(_ word: String) async throws {
        guard canEdit else { return }
        try await save(words.filter { $0 != word })
    }

    /// Shows the list as the server cleaned it.
    private func save(_ next: [String]) async throws {
        let old = words
        revision += 1
        isSaving = true
        defer { isSaving = false }
        state = .loaded(next)
        do {
            state = .loaded(try await api.settings.setBlockedWords(next))
        } catch {
            state = .loaded(old)
            throw error
        }
    }
}

extension BlockedWords.Problem: Error {}
