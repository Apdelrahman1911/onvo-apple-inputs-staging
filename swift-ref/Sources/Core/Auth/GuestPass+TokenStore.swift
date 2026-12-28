import OnvoPlay

extension GuestPass {
    /// One for the whole app, because requests that go out together must not make two guests.
    static let shared = GuestPass(store: TokenStore())

    /// Signing in or out leaves the pass alone: whoever comes back as a guest is the same guest.
    init(store: TokenStore) {
        self.init(load: { store.string(.playGuest) }, save: { store.set($0, for: .playGuest) })
    }
}
