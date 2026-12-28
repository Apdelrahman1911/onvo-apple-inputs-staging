/// Which documents a game reaches. It cannot choose the owner, the game or the account.
struct PageDocuments {
    /// `account` when saves follow the player to other devices.
    let mode: String
    private let own: (any DocumentStore)?
    private let shared: (any DocumentStore)?

    init(game: PlayGame, service: (any PlayService)?, device: any DocumentStore) {
        if !game.isPreview, let service, service.hasAccount {
            // Without its store a save has to fail. Kept only on this device it would look
            // safe, and be missing everywhere else.
            mode = "account"
            own = service.accountDocuments
        } else {
            mode = "device"
            own = device
        }
        shared = game.isPreview ? nil : service?.sharedDocuments
    }

    /// Stays on the caller's actor until the store takes over, so that calls keep their order.
    func run(_ request: StorageRequest, in link: (any RoomLink)?,
             isolation: isolated (any Actor)? = #isolation) async throws -> RawJSON {
        switch request.scope {
        case .own:
            guard let own else { throw PlayError("storage_unavailable") }
            return try await request.run(in: own)
        case .shared:
            return try await request.run(in: shared)
        case .room(let collection):
            guard let link else { throw PlayError.offline }
            return try await request.run(in: link.documents(in: collection))
        }
    }
}
