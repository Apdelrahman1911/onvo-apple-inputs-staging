import Foundation

extension ProjectBoard {
    private static weak var session: MemberSession?
    private static var current: ProjectBoard?

    /// The board of whoever is signed in. All screens of one login get the same one.
    static func of(_ app: AppModel) -> ProjectBoard {
        let account = app.status?.user.id
        if let current, session === app.session, current.account == account || !current.edits.isEmpty { return current }
        let board = ProjectBoard(api: app.api, account: account)
        session = app.session
        current = board
        return board
    }

    /// Unsaved edits and pictures leave the phone together with the account.
    static func signedOut() async {
        current = nil
        session = nil
        await EditStore(account: nil).removeEverything()
    }
}

/// The address that opens a game, by its Store ID or its play link.
enum GamePlayAddress {
    static func url(_ id: String) -> URL { OnvoConfig.webBaseURL.appendingPathComponent("games/" + id) }
}
