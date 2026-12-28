import Foundation
import Observation
import OnvoPlay

/// The way into a room from outside the player: the sheet stays open while the game loads
/// and the room decides, and the player opens once there is a seat.
///
/// `PlayCenter` owns the attempt itself, so closing the sheet does not lose it. This follows
/// it and tells whoever is there how it went.
@MainActor @Observable
final class RoomEntrance {
    struct Goal: Equatable {
        let game: String
        /// Nil for a new room.
        let room: String?

        /// A room stays the same when its host picks another game on the way.
        static func == (a: Goal, b: Goal) -> Bool { a.room == b.room && (a.room != nil || a.game == b.game) }
    }

    struct Refusal: Equatable {
        let goal: Goal
        /// The word of the service. Nil when the game itself did not start.
        let code: String?
        let text: String
    }

    struct Arrival: Equatable {
        let goal: Goal
        let room: String
    }

    /// Nil when nobody is on the way.
    private(set) var goal: Goal?
    private(set) var state: RoomEntryState = .idle
    private(set) var refusal: Refusal?
    private(set) var arrival: Arrival?

    @ObservationIgnored private let opened: OpenedRooms
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The open sheets and what each one is about. When one sheet replaces another, the new
    /// one can appear before the old one is gone, so they are told apart.
    @ObservationIgnored private var watchers: [UUID: Goal?] = [:]
    /// A game that was only started to get into a room.
    @ObservationIgnored private weak var unused: PlaySession?

    private static let tick = Duration.milliseconds(120)
    /// Leaving the last room can take five seconds, and asking whether it waits for its host more.
    private static let longestStart = 125

    init(opened: OpenedRooms) { self.opened = opened }

    func isBusy(_ goal: Goal) -> Bool { self.goal == goal }

    // MARK: Sheet

    /// Call it when a sheet appears and when its goal changes.
    func watch(_ sheet: UUID, for goal: Goal?) { watchers.updateValue(goal, forKey: sheet) }

    /// The sheet closed. A request goes on in the now playing bar; a game that was started
    /// for nothing ends.
    func unwatch(_ sheet: UUID, _ play: PlayCenter) {
        watchers[sheet] = nil
        if let refusal, !isWatched(refusal.goal) { self.refusal = nil }
        if goal == nil { endUnused(play) }
    }

    private func isWatched(_ goal: Goal) -> Bool { watchers.values.contains { $0 == goal } }

    // MARK: Entering

    /// The room this would end. Ask before calling `enter`.
    static func roomToLeave(for goal: Goal, _ play: PlayCenter) -> RoomSnapshot? {
        guard let room = play.session?.room, room.id != goal.room else { return nil }
        return room
    }

    /// Call it after the person agreed to leave another room.
    func enter(_ entry: PlayRequest.Entry, of game: Game, _ play: PlayCenter) {
        let goal: Goal
        switch entry {
        case .solo: return
        case .join(let room, _): goal = Goal(game: game.id, room: room)
        case .create: goal = Goal(game: game.id, room: nil)
        }
        let before = play.session
        let oldRoom = before?.room?.id
        if let before, before.entry.isBusy { before.cancelEntry() }
        play.open(PlayRequest(game: game, entry: entry))
        if play.pendingSwitch != nil { play.confirmSwitch() }
        // The sheet stays in front. The player comes up once there is a seat.
        play.minimize()
        guard let session = play.session else { return }
        if session !== before { unused = session }
        self.goal = goal
        state = session.entry.isBusy ? session.entry : .entering(creating: goal.room == nil)
        refusal = nil
        arrival = nil
        task?.cancel()
        task = Task { [weak self, weak play] in
            await self?.follow(session, to: goal, leaving: oldRoom, play)
        }
    }

    func cancel(_ play: PlayCenter) {
        task?.cancel()
        if goal != nil { play.session?.cancelEntry() }
        finish()
        endUnused(play)
    }

    /// Opens the player on the room that was reached. A new room is empty, so its invitation
    /// comes up once, unless the room already has a place to go.
    func stepInside(_ play: PlayCenter, showsInvite: Bool = true) {
        guard let arrival else { return }
        self.arrival = nil
        play.expand()
        guard showsInvite, arrival.goal.room == nil else { return }
        Task {
            // Two sheets can not change places at the same moment.
            try? await Task.sleep(for: .milliseconds(700))
            guard play.stage == .fullScreen, let session = play.session, session.room?.id == arrival.room,
                  session.panel == nil || session.panel == .room else { return }
            session.panel = .invite
        }
    }

    // MARK: Following

    private func follow(_ session: PlaySession, to goal: Goal, leaving oldRoom: String?, _ play: PlayCenter?) async {
        var hasStarted = false
        var quiet = 0
        while !Task.isCancelled {
            guard let play, play.session === session else { return finish() }
            if let room = session.room, goal.room.map({ $0 == room.id }) ?? (room.id != oldRoom) {
                return arrived(in: room, goal, session.game, play)
            }
            if case .failed(let failure) = session.phase {
                return refused(Refusal(goal: goal, code: nil, text: tr(PlayerWords.failure(failure))), play)
            }
            if session.entry.isBusy {
                hasStarted = true
                quiet = 0
                if state != session.entry { state = session.entry }
            } else if hasStarted, let error = session.entryError {
                return refused(Refusal(goal: goal, code: error.code, text: PlayerText.error(error)), play)
            } else {
                // Leaving the last room and taking back an older request are quiet for a moment.
                quiet += 1
                if !hasStarted, quiet > Self.longestStart {
                    return refused(Refusal(goal: goal, code: "timeout", text: tr(PlayerWords.error("timeout"))), play)
                }
                // Somebody cancelled it in the player.
                if hasStarted, quiet > 5 {
                    finish()
                    return endUnused(play)
                }
            }
            try? await Task.sleep(for: Self.tick)
        }
    }

    private func arrived(in room: RoomSnapshot, _ goal: Goal, _ game: Game, _ play: PlayCenter) {
        finish()
        unused = nil
        if goal.room == nil {
            opened.remember(OpenedRoom(id: room.id, game: game.id, name: room.name, openedAt: .now))
        }
        if isWatched(goal) {
            arrival = Arrival(goal: goal, room: room.id)
        } else if play.stage != .fullScreen {
            // In front, the player shows the room itself.
            let text = goal.room == nil ? tr("rooms.setup.opened") : tr("player.notify.admitted", ["room": room.name])
            ToastCenter.shared.success(text, action: Toast.Action(title: tr("rooms.back")) { [weak play] in play?.expand() })
        }
    }

    private func refused(_ refusal: Refusal, _ play: PlayCenter) {
        finish()
        // The game runs an old release. The next try starts with the live one.
        if refusal.code == "conflict" {
            if unused != nil { play.close() } else { play.session?.reload() }
        }
        if isWatched(refusal.goal) {
            self.refusal = refusal
        } else {
            if play.stage != .fullScreen { ToastCenter.shared.error(refusal.text) }
            endUnused(play)
        }
    }

    private func finish() {
        goal = nil
        state = .idle
    }

    /// Nobody asked for a game that plays alone in the background. An open sheet keeps it for
    /// the next try.
    private func endUnused(_ play: PlayCenter) {
        guard watchers.isEmpty, let session = unused else { return }
        unused = nil
        // Somebody who brought it to the front wants to play it.
        guard play.session === session, play.stage == .minimized, session.room == nil, !session.entry.isBusy else { return }
        play.close()
    }
}

/// Ending a room this device is not in.
extension RoomEntrance {
    /// The service only takes the order from the host's own seat, so this takes the seat for a
    /// moment. It never leaves another room for that.
    /// - Returns: whether the room is closed.
    func end(_ room: String, of game: Game, _ play: PlayCenter) async -> Bool {
        guard goal == nil, play.session?.room == nil else { return false }
        let before = play.session
        play.open(PlayRequest(game: game, entry: .join(room: room, RoomJoinOptions())))
        play.minimize()
        guard let session = play.session else { return false }
        if session !== before { unused = session }
        defer { endUnused(play) }
        guard await isSeated(in: room, session, play) else {
            if session.entry.isBusy { session.cancelEntry() }
            return false
        }
        guard session.room?.isHost == true else {
            await session.leaveRoomNow()
            return false
        }
        guard (try? await session.perform(.end)) != nil else { return false }
        // The next room can only follow once this one is gone here, too.
        for _ in 0..<40 where session.room?.id == room { try? await Task.sleep(for: Self.tick) }
        return session.room?.id != room
    }

    /// Waits for as long as a game takes to load on a slow connection.
    private func isSeated(in room: String, _ session: PlaySession, _ play: PlayCenter) async -> Bool {
        for _ in 0..<375 {
            guard play.session === session, session.entryError == nil else { return false }
            if case .failed = session.phase { return false }
            if session.room?.id == room { return true }
            guard (try? await Task.sleep(for: Self.tick)) != nil else { return false }
        }
        return false
    }
}
