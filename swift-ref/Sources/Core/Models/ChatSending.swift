import Foundation

/// `POST dms`. A retry must repeat the body of the first attempt exactly: the server then
/// answers with the id of the message it already has, and 409 for any difference.
struct DirectMessageDraft: Encodable, Sendable, Equatable {
    static let maxLength = 5000

    let client_id: String
    let recipient_id: Int
    var body: String?
    var reply_to: Int?
    var media: GameShare?
    /// Answers a story in private.
    var story_id: Int?
}

/// `POST groups/:id/messages`. The rule for retries is the same.
struct GroupMessageDraft: Encodable, Sendable, Equatable {
    let client_id: String
    var body: String?
    var reply_to: Int?
    var media: GameShare?
}

/// The answer to a send.
struct SentMessage: Decodable, Sendable, Equatable {
    let id: String
    /// The server took the message and dropped it, because the other side blocked the viewer.
    /// Show it as sent and never say why: `id` belongs to no message.
    var isDropped: Bool { id == "0" }

    private enum CodingKeys: String, CodingKey { case id }

    init(from decoder: Decoder) throws {
        id = try decoder.container(keyedBy: CodingKeys.self).decodeFlexibleID(forKey: .id)
    }
}

extension UUID {
    /// The server takes lowercase only. `uuidString` is uppercase.
    var clientID: String { uuidString.lowercased() }
}

extension String {
    /// Ids arrive as text and leave as numbers. A wrong one must fail here: sending 0 instead
    /// would act on something else.
    func wireID() throws -> Int {
        guard let id = Int(self), id > 0 else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "Not an id: \(self)")
        }
        return id
    }
}
