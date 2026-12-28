import Foundation

/// One stay in the app, from the start or the last sign-out to the next one. A guest who signs in
/// goes on with the same visit, so a text they began is still sent. When a login ends, everything
/// that was still running for it ends too, see `VisitTokens`.
struct Visit: Identifiable {
    let id = UUID()
    let api: OnvoAPI
    private let tokens: VisitTokens

    init(_ login: any TokenProviding) {
        tokens = VisitTokens(login)
        api = OnvoAPI(client: APIClient(tokens: tokens))
    }

    func end() { tokens.end() }
}
