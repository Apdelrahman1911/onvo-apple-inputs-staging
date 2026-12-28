import Foundation

/// Which faces stand for a room. It never makes anybody up: who does not show themselves is a neutral face.
enum RoomCluster {
    enum Face: Hashable {
        case person(RoomFace)
        case neutral
        /// So many more people.
        case more(Int)
    }

    /// Up to four, the host first. Empty when nobody is there.
    static func faces(_ people: [RoomFace], occupied: Int) -> [Face] {
        let all = taken(people, occupied: occupied)
        return all.count > 4 ? all.prefix(3) + [.more(all.count - 3)] : all
    }

    /// Every seat of the room, the taken ones first. Nil is a free one.
    static func seats(_ people: [RoomFace], occupied: Int, capacity: Int, atMost limit: Int = 16) -> [Face?] {
        let all = taken(people, occupied: occupied)
        let free = max(capacity - all.count, 0)
        return Array((all.map(Optional.some) + Array(repeating: nil, count: free)).prefix(limit))
    }

    private static func taken(_ people: [RoomFace], occupied: Int) -> [Face] {
        // The answers can be of two moments: somebody who left is not a person too many.
        let shown = (people.filter(\.isHost) + people.filter { !$0.isHost }).prefix(max(occupied, 0))
        return shown.map(Face.person) + Array(repeating: .neutral, count: max(occupied, 0) - shown.count)
    }
}
