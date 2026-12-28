import Foundation

/// Stories live for a day, with a plan up to three. Guests can read them, everything else needs an account.
struct StoriesAPI: Sendable {
    let client: APIClient

    // MARK: Reading
    // Guests read without a token. Older servers take the one of a guest for a member with a broken number.

    /// People the viewer follows come first, and stories already seen come last. With `tray` a server that
    /// has to cut the list sends whole people instead, and no next page.
    static let tray = Endpoint.get("stories", query: ["limit": "200", "tray": "1"], cache: true)

    func tray() async throws -> ArrayPage<Story> { try await client.array(Self.tray) }

    /// One story, with the others of that person when the server knows how to add them.
    func series(storyId: String) async throws -> StorySeries {
        try await client.request(.get("stories/\(storyId)", query: ["series": "1"]))
    }

    /// People who saw the viewer's own story. Empty for the stories of others.
    func viewers(storyId: String) async throws -> [StoryViewer] {
        try await client.array(.get("stories/viewers", query: ["story_id": storyId])).items
    }

    /// People who liked the viewer's own story, newest first. Empty for the stories of others.
    func likes(storyId: String) async throws -> [StoryViewer] {
        try await client.array(.get("stories/\(storyId)/likers")).items
    }

    func likers(storyId: String) async throws -> [Author] { try await likes(storyId: storyId).compactMap(\.user) }

    func comments(storyId: String) async throws -> [StoryComment] {
        try await client.array(.get("stories/\(storyId)/comments")).items
    }

    // MARK: Writing

    /// Counts a view. The server does not count guests.
    func view(storyId: String) async throws {
        try await client.send(.post("stories/views", body: ["id": try storyId.wireID()]))
    }

    /// Answers with the id. 429 when all places are taken.
    func create(_ draft: NewStory) async throws -> String {
        let answer: IdResponse = try await client.request(.post("stories", body: draft))
        return answer.id
    }

    /// All of them or none. Answers with the ids in the same order. Older servers do not have this address.
    func create(_ photos: NewPhotoStories) async throws -> [String] {
        struct Answer: Decodable, Sendable { let ids: [String] }
        let answer: Answer = try await client.request(.post("stories/batch", body: photos))
        return answer.ids
    }

    /// Nil takes the caption away.
    func editCaption(storyId: String, caption: String?) async throws {
        struct Body: Encodable {
            let caption: String?
            enum CodingKeys: String, CodingKey { case caption }

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(caption, forKey: .caption)
            }
        }
        try await client.send(.patch("stories/\(storyId)", body: Body(caption: caption)))
    }

    func remove(storyId: String) async throws {
        try await client.send(.delete("stories", body: ["id": try storyId.wireID()]))
    }

    func setLiked(_ liked: Bool, storyId: String) async throws -> Bool {
        try await like(liked, "stories/\(storyId)/likes")
    }

    /// Answers a story in private, as a message to its author.
    func reply(to story: Story, body: String, clientID: String) async throws -> SentMessage {
        try await DirectAPI(client: client).send(DirectMessageDraft(
            client_id: clientID, recipient_id: try story.user.id.wireID(), body: body, story_id: try story.id.wireID()))
    }

    /// `parentCommentId` is a comment on the story itself. A reply to a reply is refused.
    func addComment(storyId: String, body: String, parentCommentId: String? = nil, isAnonymous: Bool = false) async throws -> StoryComment {
        struct Body: Encodable { let body: String; let parent_comment_id: Int?; let is_anonymous: Bool }
        return try await client.request(.post("stories/\(storyId)/comments", body: Body(
            body: body, parent_comment_id: try parentCommentId?.wireID(), is_anonymous: isAnonymous)))
    }

    func setCommentLiked(_ liked: Bool, commentId: String) async throws -> Bool {
        try await like(liked, "stories/comments/\(commentId)/likes")
    }

    private func like(_ liked: Bool, _ path: String) async throws -> Bool {
        let answer: LikedResponse = try await client.request(liked ? .post(path) : .delete(path))
        return answer.liked
    }
}
