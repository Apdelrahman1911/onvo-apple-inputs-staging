import Foundation
import Observation
import OnvoPlay

/// The public profiles behind the seats of a room.
@MainActor @Observable
final class RoomPeople {
    private(set) var bySeat: [String: RoomPerson] = [:]

    /// The names of new people arrived.
    @ObservationIgnored var onNames: () -> Void = {}
    @ObservationIgnored private let lookUp: () async throws -> [RoomSeatProfile]
    /// The membership that was looked up last. World updates and moderation do not change it.
    @ObservationIgnored private var known: Membership?

    private struct Membership: Equatable {
        let room: String
        let seats: [String]
    }

    /// - Parameter lookUp: asks the room this player is in.
    init(lookUp: @escaping () async throws -> [RoomSeatProfile]) {
        self.lookUp = lookUp
    }

    /// One lookup for everybody, each time somebody comes or goes.
    func follow(_ room: RoomSnapshot?) {
        let membership = room.map { Membership(room: $0.id, seats: $0.members.map(\.id)) }
        guard membership != known else { return }
        known = membership
        let visible = Set(room?.members.filter { !$0.guest && $0.anonymous != true }.map(\.id) ?? [])
        // People who stay keep their name while the new list is on its way.
        bySeat = bySeat.filter { visible.contains($0.key) }
        guard membership != nil, !visible.isEmpty else { return }
        Task {
            guard let rows = try? await lookUp() else {
                // The next change of the room asks again.
                if known == membership { known = nil }
                return
            }
            guard known == membership else { return }
            bySeat = Dictionary(rows.filter { visible.contains($0.seat) }.map { ($0.seat, $0.profile) },
                                uniquingKeysWith: { first, _ in first })
            onNames()
        }
    }

    /// "Lina", "@lina", a nickname, "Guest 4F2A": the same names the browser player shows.
    func name(of seat: String, in room: RoomSnapshot?) -> String {
        let member = room?.member(seat)
        if let person = bySeat[seat], member != nil {
            if let name = person.displayName, !name.isEmpty { return name }
            return "@" + person.username
        }
        if let nickname = member?.nickname { return nickname }
        let kind = member?.anonymous == true ? "anonymous" : member?.guest == true ? "guest" : "player"
        return tr("player.member." + kind, ["code": String(seat.suffix(4)).uppercased()])
    }
}
