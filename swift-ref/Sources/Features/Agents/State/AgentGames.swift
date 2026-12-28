import Foundation
import Observation

/// The games that agents can be tied to: the own projects, and the names of all others that a
/// connection mentions.
@MainActor @Observable
final class AgentGames {
    private(set) var projects: LoadState<[GameDraft]> = .idle
    private var others: [String: Game] = [:]
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private var asked: Set<String> = []

    init(api: OnvoAPI) { self.api = api }

    var ids: Set<String> { Set((projects.value ?? []).map(\.id)) }

    func project(_ id: String?) -> GameDraft? { projects.value?.first { $0.id == id } }

    /// The ID while nothing better is known.
    func title(_ id: String) -> String {
        [project(id)?.manifest.title, others[id]?.title].compactMap { $0 }.first { !$0.isEmpty } ?? id
    }

    func cover(_ id: String) -> String? { project(id)?.manifest.cover ?? others[id]?.cover }

    func load() async {
        projects.begin()
        do {
            projects.finish(.success(try await api.build.projects(limit: 50).items))
        } catch {
            projects.finish(.failure(error))
        }
    }

    /// Names and covers of games that are not in the own list. Each one is asked for once.
    func name(_ games: [String]) async {
        let missing = Set(games).subtracting(ids).subtracting(asked)
        guard !missing.isEmpty else { return }
        asked.formUnion(missing)
        guard let found = try? await api.games.cards(missing.sorted()) else { return asked.subtract(missing) }
        for game in found { others[game.id] = game }
    }

    /// A game in the Store. Nil when it is not there, an error when nobody knows.
    func published(_ id: String) async throws -> Game? {
        do {
            let game = try await api.games.card(id)
            others[id] = game
            return game
        } catch where (error as? APIError)?.httpStatus == 404 {
            return nil
        }
    }
}
