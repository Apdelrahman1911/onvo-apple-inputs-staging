import Foundation

/// The stories of one person that still run, the oldest first.
struct StoryPerson: Equatable, Sendable, Identifiable {
    let user: Author
    let stories: [Story]

    var id: String { user.id }
    var isSeen: Bool { stories.allSatisfy(\.seen) }
    /// Where watching goes on: after what was seen already.
    var start: Story { stories.first { !$0.seen } ?? stories[0] }
    /// The game that the mark on the ring stands for.
    var game: GameRef? { start.anyGame ?? stories.lazy.compactMap(\.anyGame).first }
}

/// The row of rings: one for each person, in the order of the server.
struct StoryRings: Equatable, Sendable {
    /// My stories have their place at the beginning of the row.
    let own: StoryPerson?
    let others: [StoryPerson]

    /// - Parameters:
    ///   - me: my account ID. Nil for a guest.
    ///   - blocked: people whose stories disappear at once, before the server is asked again.
    init(_ stories: [Story], me: String?, blocked: Set<String> = [], now: Date = Date()) {
        var order: [String] = []
        var found: [String: [Story]] = [:]
        for story in stories where !story.hasEnded(at: now) && !blocked.contains(story.user.id) {
            if found[story.user.id] == nil { order.append(story.user.id) }
            found[story.user.id, default: []].append(story)
        }
        let people = order.compactMap { id in
            found[id].map { StoryPerson(user: $0[0].user, stories: $0.oldestFirst()) }
        }
        own = people.first { $0.id == me }
        others = people.filter { $0.id != me }
    }

    /// Everything that plays when this ring is tapped. My own stories play alone.
    func order(from person: StoryPerson) -> [String] {
        (person.id == own?.id ? [person] : others).flatMap { $0.stories.map(\.id) }
    }
}

extension [Story] {
    /// Stories that were shared together have the same time. Then the number decides.
    func oldestFirst() -> [Story] {
        sorted { a, b in
            // Dates of the same shape can be compared as text.
            a.createdAt == b.createdAt ? a.id.compare(b.id, options: .numeric) == .orderedAscending : a.createdAt < b.createdAt
        }
    }
}
