import Foundation
import Observation

/// The live games behind the cards in posts, stories and chats. Many cards of one game share
/// one request, and an answer counts for a minute.
@MainActor @Observable
final class SharedGames {
    private(set) var games: [String: LoadState<Game>] = [:]

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var readAt: [String: Date] = [:]
    private static let fresh: TimeInterval = 60

    init(api: OnvoAPI) { self.api = api }

    func game(_ id: String) -> Game? { games[id]?.value }

    /// Does nothing while the last answer is young, whether it was good or bad.
    func load(_ id: String, again: Bool = false) async {
        if let task = running[id] { return await task.value }
        if !again, let last = readAt[id], Date.now.timeIntervalSince(last) < Self.fresh { return }
        let task = Task {
            var state = games[id] ?? .idle
            state.begin()
            games[id] = state
            do {
                state.finish(.success(try await api.games.card(id)))
            } catch {
                // A game that was taken down does not stay on screen as if it could be played.
                if let error = error as? APIError, error.httpStatus == 404 { state = .failed(error) } else { state.finish(.failure(error)) }
            }
            games[id] = state
            if case .idle = state { readAt[id] = nil } else { readAt[id] = .now }
            // Cleared here: whoever waited may go on first, and must be able to ask again.
            running[id] = nil
        }
        running[id] = task
        await task.value
    }

    /// A screen that has just loaded the game saves the card a request.
    func keep(_ game: Game) {
        games[game.id] = .loaded(game)
        readAt[game.id] = .now
    }

    /// The facts for the rule of the cards.
    func release(for ref: GameRef) -> GameCardState.Lookup<GameCardState.Release> {
        let state = games[ref.id] ?? .idle
        // Without a network this can be a copy from before the card was made. It knows
        // nothing about the card, and must not call it outdated.
        if ref.kind != .game, let game = state.value, let version = ref.version, game.version < version { return .failed }
        return state.lookup.map { GameCardState.Release(version: $0.version, guests: $0.allowsGuests) }
    }
}

extension LoadState where Value: Equatable & Sendable {
    /// The same in the words of `GameCardState`, where a 404 is an answer.
    var lookup: GameCardState.Lookup<Value> {
        switch self {
        case .idle, .loading: .loading
        case .loaded(let value): .ready(value)
        case .failed(let error): error.httpStatus == 404 ? .missing : .failed
        }
    }
}

extension GameCardState.Lookup {
    func map<New: Equatable & Sendable>(_ change: (Value) -> New) -> GameCardState.Lookup<New> {
        switch self {
        case .loading: .loading
        case .failed: .failed
        case .missing: .missing
        case .ready(let value): .ready(change(value))
        }
    }
}
