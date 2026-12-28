import Foundation
import Observation
import OnvoPlay

@MainActor @Observable
final class CreateRoomModel {
    enum GameState {
        case choosing, loading
        case failed(any Error)
        case ready(Game)
    }

    private(set) var game: GameState
    var form: NewRoomForm?
    /// Somebody wanted a room for a game for one.
    private(set) var isSolo = false
    private(set) var benefits: RoomBenefits?
    /// The own country, for the note next to the allowed ones.
    private(set) var country: String?
    private(set) var refusal: RoomEntrance.Refusal?
    /// After `room_limit`: the rooms that stand in the way.
    private(set) var hosted: [OpenedRoom] = []
    private(set) var isLoadingHosted = false
    private(set) var ending: Set<String> = []
    private(set) var endFailed = false

    @ObservationIgnored private let board: RoomBoard
    @ObservationIgnored private let target: GameTarget?
    @ObservationIgnored let needsPublicRoom: Bool

    init(target: GameTarget?, board: RoomBoard, needsPublicRoom: Bool) {
        self.target = target
        self.board = board
        self.needsPublicRoom = needsPublicRoom
        if let card = target?.card, card.isMultiplayer {
            game = .ready(card)
            form = NewRoomForm(card)
        } else {
            game = target == nil ? .choosing : .loading
        }
    }

    var chosen: Game? {
        if case .ready(let game) = game { return game }
        return nil
    }

    var goal: RoomEntrance.Goal? { chosen.map { RoomEntrance.Goal(game: $0.id, room: nil) } }
    var isAtLimit: Bool { refusal?.code == "room_limit" }

    // MARK: Game

    func load() async {
        guard case .loading = game, let target else { return }
        do { choose(try await board.card(target)) } catch {
            if let error = APIError.shown(error) { game = .failed(error) }
        }
    }

    func retry() async {
        game = .loading
        await load()
    }

    func changeGame() { game = .choosing }

    /// Nobody can share a room in a game for one.
    func choose(_ game: Game) {
        guard game.isMultiplayer else {
            isSolo = true
            self.game = .choosing
            return
        }
        isSolo = false
        form = form?.moved(to: game) ?? NewRoomForm(game)
        refusal = nil
        self.game = .ready(game)
    }

    // MARK: Plan

    func loadPlan(member: String?) async {
        if let member { board.opened.restore(for: member) }
        guard let game = chosen else { return }
        if let answer = try? await board.api.rooms.benefits(game.id) { benefits = answer }
        if country == nil, let member { country = try? await board.api.users.profile(idOrUsername: member).country }
    }

    // MARK: Opening

    func startsTrying() { refusal = nil }

    func refused(_ refusal: RoomEntrance.Refusal) async {
        self.refusal = refusal
        if isAtLimit { await loadHosted() }
    }

    private func loadHosted() async {
        isLoadingHosted = true
        hosted = await board.openRooms(isMember: true)
        isLoadingHosted = false
    }

    /// - Returns: whether there is a free place now.
    func end(_ room: OpenedRoom, _ play: PlayCenter) async -> Bool {
        guard ending.insert(room.id).inserted else { return false }
        defer { ending.remove(room.id) }
        endFailed = false
        do {
            guard try await board.end(room, play) else {
                endFailed = true
                return false
            }
            hosted.removeAll { $0.id == room.id }
            return true
        } catch {
            endFailed = true
            return false
        }
    }
}
