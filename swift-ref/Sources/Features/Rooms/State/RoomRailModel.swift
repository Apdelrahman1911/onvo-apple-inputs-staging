import Foundation
import Observation

/// The rooms of a rail. Those of the popular games belong to the `RoomBoard`: a list builds its rows
/// only when they are about to be seen, and a rail that starts to load then grows under the finger.
@MainActor @Observable
final class RoomRailModel {
    let game: GameTarget?
    private(set) var feed = RoomFeed()
    /// Nobody knows yet whether there is a room. The rail keeps its place meanwhile.
    private(set) var isWaiting = true

    /// The board holds this model.
    @ObservationIgnored private weak var board: RoomBoard?
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var loading: Task<Void, Never>?

    private static let popularGames = 12
    private static let most = 10

    init(game: GameTarget?, board: RoomBoard) {
        self.game = game
        self.board = board
    }

    var rooms: [RoomItem] { Array(feed.items.prefix(Self.most)) }
    /// Only the popular games offer themselves. The page of a game has its own button.
    var hosts: [Game] { game == nil && feed.items.isEmpty ? Array(feed.games.prefix(Self.most)) : [] }

    /// Before the rail is on screen.
    func prepare() async {
        if !hasLoaded { await load() }
    }

    /// For as long as it is on screen.
    func refresh() async {
        guard hasLoaded else { return await load() }
        guard loading == nil, let games = feed.pages.first,
              let entries = try? await board?.directory(games, isRefresh: true) else { return }
        var next = feed
        next.update(entries, of: games)
        // New rooms join at the end, so nothing on screen moves.
        next.appendArrivals()
        if next != feed { withOnvoAnimation { feed = next } }
    }

    /// From the start and in the best order. What was there stays when it fails.
    /// Whoever asks meanwhile waits for the same answer, and leaving the screen does not end it.
    func load() async {
        if let loading { return await loading.value }
        let task = Task { await read() }
        loading = task
        await task.value
        loading = nil
    }

    private func read() async {
        defer { if isWaiting { withOnvoAnimation { isWaiting = false } } }
        guard let board, !board.isResting, let games = try? await firstGames(board), !games.isEmpty,
              let entries = try? await board.directory(games, isRefresh: false) else { return }
        var next = RoomFeed()
        next.append(games, entries)
        next.arrange()
        hasLoaded = true
        withOnvoAnimation {
            feed = next
            isWaiting = false
        }
    }

    private func firstGames(_ board: RoomBoard) async throws -> [Game] {
        guard let game else { return Array(try await board.onlineGames().items.prefix(Self.popularGames)) }
        let card = try await board.card(game)
        return card.isMultiplayer ? [card] : []
    }
}
