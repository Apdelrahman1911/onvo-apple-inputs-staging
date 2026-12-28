import Foundation

/// Invitations to play that were sent in a post, a message or a story.
struct InvitesAPI: Sendable {
    let client: APIClient

    /// A 404 means that the invitation is over.
    func state(_ source: InviteSource) async throws -> RoomInvite {
        try await client.request(.get(source.path))
    }

    /// Says that the viewer wants to play. A 409 means that it no longer takes answers.
    func setInterested(_ interested: Bool, _ source: InviteSource) async throws -> RoomInvite {
        struct Body: Encodable { let interested: Bool }
        return try await client.request(.put(source.path, body: Body(interested: interested)))
    }

    /// Gives the invitation a room, which tells everyone who wanted to play. Nil takes the
    /// room away. Only for the sender. False when nothing had to change.
    @discardableResult
    func attach(room: String?, to source: InviteSource) async throws -> Bool {
        struct Answer: Decodable { let updated: Bool }
        let answer: Answer = try await client.request(.patch(source.path, body: AttachRoom(room: room)))
        return answer.updated
    }

    struct AttachRoom: Encodable {
        let room: String?

        private enum CodingKeys: String, CodingKey { case room = "room_id" }

        /// `null` is a value here, not a missing one.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(room, forKey: .room)
        }
    }
}
