import Foundation

/// A game as the outbox keeps it on disk. The card and the request are both made from it.
struct QueuedGame: Codable, Hashable, Sendable {
    let id: String
    var kind: GameShareKind = .game
    var room: String?
    var shot: Int?
    var title: String?
    var image: String?
    var creator: String?

    init(_ ref: GameRef) {
        id = ref.id
        kind = ref.kind
        room = ref.room
        shot = ref.shot == 0 ? nil : ref.shot
        title = ref.title
        image = ref.image
        creator = ref.creator
    }

    /// Draws the bubble before the server answers.
    var card: GameRef { GameRef(id: id, kind: kind, room: room, shot: shot ?? 0, title: title, image: image, creator: creator) }
    var share: GameShare { GameShare(id: id, kind: kind, room: room, shot: shot) }
}

/// A message on its way. Everything that goes into the request is fixed when it is made, so
/// every attempt sends the same body under the same `client_id`.
struct OutboxMessage: Codable, Identifiable, Hashable, Sendable {
    enum Failure: String, Codable, Sendable {
        /// Privacy settings or a block refuse it.
        case notAllowed
        /// The text holds words the server does not take.
        case rejected
        case replyGone, roomClosed, other
    }

    enum State: Codable, Hashable, Sendable { case sending, waiting, failed(Failure), sent }

    /// The `client_id`.
    let id: String
    let chat: ChatID
    let body: String?
    let game: QueuedGame?
    let reply: ChatQuote?
    let createdAt: Date
    var state: State = .sending
    var attempts = 0

    init(to chat: ChatID, body: String?, game: GameRef? = nil, reply: ChatQuote? = nil,
         id: UUID = UUID(), createdAt: Date = Date()) {
        self.id = id.clientID
        self.chat = chat
        let text = body?.trimmed(to: DirectMessageDraft.maxLength) ?? ""
        self.body = text.isEmpty ? nil : text
        self.game = game.map(QueuedGame.init)
        self.reply = reply
        self.createdAt = createdAt
    }

    enum Next: Equatable, Sendable { case retry(after: TimeInterval), fail(Failure) }

    /// What to do after a failed attempt. `attempts` counts it already.
    func next(after error: APIError) -> Next {
        switch error.httpStatus {
        case 0 where error.rawCode != "network_error": .fail(.other)
        // The session is being renewed. Signing out deletes the outbox.
        case 401: .retry(after: 30)
        case 429: .retry(after: 10)
        case 0, 500...: .retry(after: min(30, pow(2, Double(max(1, attempts)))))
        case 403: .fail(.notAllowed)
        case 404 where game?.kind == .room, 409 where game?.kind == .room: .fail(.roomClosed)
        case 404 where game == nil && reply != nil: .fail(.replyGone)
        case 422: .fail(.rejected)
        default: .fail(.other)
        }
    }
}
