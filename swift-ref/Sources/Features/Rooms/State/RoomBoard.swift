import Foundation
import Observation
import OnvoPlay

/// The public rooms of the games that are on screen. One request per game at a time,
/// however many cards ask for it, and nothing about rooms of others is ever stored.
@MainActor @Observable
final class RoomBoard {
    /// Public rooms by game. No entry means that nobody has asked yet.
    private(set) var rooms: [String: LoadState<[Room]>] = [:]
    /// Those who show themselves, by room.
    private(set) var faces: [String: [RoomFace]] = [:]
    /// The games that shared rooms went on with, by room. Their cards were sent with another one.
    private(set) var moves: [String: Game] = [:]
    /// The rooms people are in, by the name or ID their profile was opened with.
    private(set) var presence: [String: Presence] = [:]

    /// Somebody plays in a public room and shows it.
    struct Presence: Equatable {
        let person: Profile.ID
        let name: String
        let avatarUrl: String?
        let isHosting: Bool
        let item: RoomItem
    }

    let opened: OpenedRooms
    let entrance: RoomEntrance
    /// Open rooms of the popular games, the same on every page that shows them.
    @ObservationIgnored private(set) lazy var popular = RoomRailModel(game: nil, board: self)

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored private let lookup: RoomLookup
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var cards: [String: Game] = [:]
    @ObservationIgnored private var people: [String: Profile] = [:]
    @ObservationIgnored private var codes: [String: String] = [:]
    @ObservationIgnored private var pace = RoomPace()
    @ObservationIgnored private var tellsRooms = true
    /// When a shared room was looked for that is not in the list of its game.
    @ObservationIgnored private var soughtAt: [String: Date] = [:]

    init(api: OnvoAPI) {
        self.api = api
        lookup = RoomLookup(api: api)
        opened = OpenedRooms()
        entrance = RoomEntrance(opened: opened)
    }

    // MARK: Rooms

    /// Reads the rooms of a game again. Callers repeat this only while they are visible.
    func refresh(_ game: String) async {
        if let task = running[game] { return await task.value }
        // What is on screen can wait for its turn. A first look can not.
        guard rooms[game]?.value == nil || pace.isOpen(at: .now) else { return }
        let task = Task {
            var state = rooms[game] ?? .idle
            state.begin()
            rooms[game] = state
            do {
                if GameID.isLink(game) {
                    state.finish(.success(try await api.rooms.list(game)))
                } else {
                    // The directory knows who is there, and the list of one game does not.
                    let entries = try await api.rooms.directory([game])
                    note(entries)
                    state.finish(.success(entries.map(\.room)))
                }
                pace.answered()
            } catch {
                state.finish(.failure(error))
                note(error)
            }
            rooms[game] = state
            // Cleared here: whoever waited may go on first, and must be able to ask again.
            running[game] = nil
        }
        running[game] = task
        await task.value
    }

    /// The service asked for fewer questions.
    var isResting: Bool { !pace.isOpen(at: .now) }

    /// Public rooms of up to 24 games. Nil while the service wants fewer questions.
    func directory(_ games: [Game], isRefresh: Bool) async throws -> [RoomEntry]? {
        if isRefresh, !pace.isOpen(at: .now) { return nil }
        do {
            let entries = try await api.rooms.directory(games.map(\.id))
            pace.answered()
            note(entries)
            return entries
        } catch {
            note(error)
            if isRefresh, (error as? APIError)?.httpStatus == 429 { return nil }
            throw error
        }
    }

    /// One room with everything the service tells this login, private rooms too.
    func info(_ room: String, of game: Game, isMember: Bool) async throws -> RoomListing {
        try await lookup.info(room, of: game, isMember: isMember)
    }

    /// For a shared room that the list of its game does not have. Either it is closed, or it plays something else.
    func seek(_ room: String, of ref: GameRef) async {
        guard let version = ref.version, pace.isOpen(at: .now), soughtAt[room].map({ Date.now.timeIntervalSince($0) > 60 }) ?? true else { return }
        soughtAt[room] = .now
        do {
            guard let found = try await api.rooms.listing(room, game: ref.id, version: version) else { return }
            await moved(room, to: found.game, from: ref.id)
        } catch {
            note(error)
        }
    }

    func moved(_ room: String, to game: String, from old: String) async {
        guard game != old, moves[room]?.id != game, let card = try? await card(GameTarget(id: game)) else { return }
        moves[room] = card
    }

    private func note(_ entries: [RoomEntry]) {
        for entry in entries where faces[entry.id] != entry.people { faces[entry.id] = entry.people }
    }

    private func note(_ error: any Error) {
        if (error as? APIError)?.httpStatus == 429 { pace.refused(at: .now) }
    }

    // MARK: Games

    /// The card of a game, from memory when some screen has seen it.
    func card(_ target: GameTarget, isFresh: Bool = false) async throws -> Game {
        if !isFresh, let known = target.card ?? cards[target.id] { return known }
        let game = try await api.games.card(target.id)
        cards[game.id] = game
        return game
    }

    /// Games to look for rooms in: those that have one, or all of them when nobody plays or the server is
    /// too old to tell.
    func gamesWithRooms(offset: Int) async throws -> Page<Game> {
        if tellsRooms {
            do {
                let page = try await api.games.list(GameQuery(mode: .online, hasRooms: true), offset: offset)
                for game in page.items { cards[game.id] = game }
                if offset > 0 || !page.items.isEmpty { return page }
            } catch let error as APIError where error.httpStatus == 422 || error.httpStatus == 400 {
                tellsRooms = false
            }
        }
        return try await onlineGames(offset: offset)
    }

    func onlineGames(offset: Int = 0) async throws -> Page<Game> {
        let page = try await api.games.list(GameQuery(mode: .online, sort: .popular), offset: offset)
        for game in page.items { cards[game.id] = game }
        return page
    }

    // MARK: Profiles

    /// The room of somebody whose profile is on screen. Everything that fails means that
    /// there is nothing to show.
    func refreshPresence(_ handle: String) async {
        guard pace.isOpen(at: .now) else { return }
        do {
            let person: Profile
            if let known = people[handle] { person = known } else {
                person = try await api.users.profile(idOrUsername: handle)
                people[handle] = person
            }
            guard let found = try await api.rooms.room(ofMember: person.id) else {
                presence[handle] = nil
                return
            }
            let game = try await card(GameTarget(id: found.game))
            presence[handle] = Presence(person: person.id, name: person.displayName ?? person.username,
                                        avatarUrl: person.avatarUrl, isHosting: found.hosting,
                                        item: RoomItem(game: game, room: found.room))
        } catch {
            note(error)
            // A lost answer keeps the card for one more round, a refusal takes it away.
            if let error = error as? APIError, (400..<500).contains(error.httpStatus), error.httpStatus != 429 {
                presence[handle] = nil
            }
        }
    }

    // MARK: Own rooms

    /// The code of a room this app opened, for its invitation. Never stored and never in a link.
    func code(of room: String) -> String? { codes[room] }
    func keep(code: String, of room: String) { codes[room] = code }

    /// The end of a login. A new session that never knew an account leaves the file alone.
    func signedOut() {
        if opened.isRestored { opened.clear() }
        codes = [:]
    }

    /// Those rooms of this app that still exist, or whose fate nobody could tell.
    func openRooms(isMember: Bool) async -> [OpenedRoom] {
        var alive: [OpenedRoom] = []
        for room in opened.rooms {
            guard let now = await current(room, isMember: isMember) else {
                opened.forget(room.id)
                continue
            }
            if now != room { opened.remember(now) }
            alive.append(now)
        }
        return alive
    }

    /// The room with the game it plays by now. Nil only when the service says that it is gone.
    private func current(_ room: OpenedRoom, isMember: Bool) async -> OpenedRoom? {
        do {
            let answer = try await info(room.id, of: try await card(GameTarget(id: room.game)), isMember: isMember)
            return OpenedRoom(id: room.id, game: answer.game ?? room.game, name: room.name, openedAt: room.openedAt)
        } catch {
            return RoomProblem(error) == .gone ? nil : room
        }
    }

    /// Closes a room this login opened.
    /// - Returns: false when it is still open.
    func end(_ room: OpenedRoom, _ play: PlayCenter) async throws -> Bool {
        let isInside = play.session?.room?.id == room.id
        if isInside {
            try await play.session?.perform(.end)
            for _ in 0..<40 where play.session?.room?.id == room.id { try? await Task.sleep(for: .milliseconds(120)) }
        } else {
            do {
                try await api.rooms.control(room.id, game: room.game, .end)
            } catch let error as APIError where RoomProblem(error) == .gone {
                // Said about a closed room, and also about one that this login has no seat in.
                if let now = await current(room, isMember: true) {
                    guard await entrance.end(room.id, of: try await card(GameTarget(id: now.game)), play) else { return false }
                }
            }
        }
        opened.forget(room.id)
        return true
    }
}
