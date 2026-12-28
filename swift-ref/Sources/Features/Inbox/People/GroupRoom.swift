import Foundation

/// How many people fit into a group.
struct GroupRoom: Equatable, Sendable {
    let fewest: Int
    let most: Int

    /// A new group. Whoever makes it counts as well.
    static let new = GroupRoom(fewest: 2, most: ChatGroup.maxMembers - 1)

    /// - Parameter members: how many are in the group already.
    static func adding(to members: Int) -> GroupRoom { GroupRoom(fewest: 1, most: max(0, ChatGroup.maxMembers - members)) }

    func fits(_ count: Int) -> Bool { count >= fewest && count <= most }
}
