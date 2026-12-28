import Foundation

/// A room that is opened in order to give it to somebody.
struct RoomErrand: Equatable, Sendable {
    enum Purpose: Hashable, Sendable {
        /// The room goes onto an invitation, so it has to be public.
        case invite(InviteSource)
        case chat(ChatID, name: String)
    }

    /// The room, once this device sits in it.
    struct Arrival: Equatable, Sendable {
        let room: String
        let isListed: Bool
        let title: String
    }

    enum Result: Equatable {
        case done(RoomErrand)
        case failed(RoomErrand, Arrival, AttachProblem)
    }

    let purpose: Purpose
    let game: String
    /// The room this device was in before. It is not the new one.
    var knownRoom: String?

    var needsPublicRoom: Bool { if case .invite = purpose { true } else { false } }

    /// A new room needs a moment until the directory knows it.
    static let pauses: [Duration] = [.milliseconds(300), .milliseconds(600), .seconds(1), .seconds(2), .seconds(2)]
}

/// The attempt belongs to the login, not to a view: the sheet that asked for the room is
/// long gone when the room is there.
extension InviteBoard {
    /// Call right before the sheet that creates the room opens.
    func begin(_ errand: RoomErrand) {
        dropErrand()
        errandResult = nil
        self.errand = errand
    }

    /// Sends the room that this device sits in to a chat, without opening another one.
    func invite(_ chat: ChatID, name: String, to room: Room, of game: Game) {
        guard errandTask == nil else { return }
        errandResult = nil
        arrived(RoomErrand.Arrival(room: room.id, isListed: room.listed, title: PlayerText.title(of: game)),
                for: RoomErrand(purpose: .chat(chat, name: name), game: game.id))
    }

    /// Nobody opened a room, or its host left before it was ready. Nothing is given away.
    func dropErrand() {
        errandTask?.cancel()
        errandTask = nil
        errand = nil
    }

    /// This device sits in the new room.
    func arrived(_ arrival: RoomErrand.Arrival, for errand: RoomErrand) {
        guard errandTask == nil else { return }
        self.errand = errand
        errandTask = Task {
            let problem = await hand(over: arrival, for: errand)
            guard !Task.isCancelled else { return }
            errandTask = nil
            self.errand = nil
            errandResult = problem.map { .failed(errand, arrival, $0) } ?? .done(errand)
        }
    }

    private func hand(over arrival: RoomErrand.Arrival, for errand: RoomErrand) async -> AttachProblem? {
        switch errand.purpose {
        case .invite(let source):
            do throws(AttachProblem) {
                try await attach(arrival.room, to: source, isNew: true)
                return nil
            } catch {
                return error
            }
        case .chat(let chat, _):
            let plan = SharePlan(game: errand.game, isMultiplayer: true,
                                 room: SharePlan.RoomFacts(id: arrival.room, isListed: arrival.isListed))
            let card = plan.takesCard ? GameRef(id: errand.game, kind: .room, room: arrival.room, title: arrival.title) : nil
            // One message for all attempts, so that it can arrive only once.
            let message = OutboxMessage(to: chat, body: plan.text(""), game: card)
            var pauses = RoomErrand.pauses[...]
            while let failure = await Delivery(api: api, sleep: sleep).send(message) {
                if failure.reason == .roomClosed, let pause = pauses.popFirst(), (try? await sleep(pause)) != nil { continue }
                if failure.reason == .roomClosed { return .roomClosed }
                // The server answered, but could not make the card. The address still leads into the room.
                guard failure.reason == .other, failure.status != 0, card != nil,
                      let plain = plan.parcel("", card: card)?.plain else { return .failed }
                return await Delivery(api: api, sleep: sleep).send(OutboxMessage(to: chat, body: plain)) == nil ? nil : .failed
            }
            return nil
        }
    }
}
