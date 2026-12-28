import Foundation
import OnvoPlay

/// The engine of one build of a game. A new build gets a new one, because rooms and grants
/// belong to a build.
@MainActor
final class PlayEngine {
    let game: PlayGame
    let session: GameSession
    let service: any PlayService
    /// Short calls that must keep their order. Entering a room takes long and has its own task.
    let calls = OrderedCalls()

    /// - Parameter api: the address the app's own requests go to, so that both always meet the same server.
    init(game: PlayGame, api: URL, account: any PlayAccount, sessionID: String?, accountID: String?, files: PlayFiles) throws {
        self.game = game
        service = try DemoPlay.service(for: game) ?? PlayClient(game: game, api: api, sessionID: sessionID, identity: account)
        session = GameSession(game: game, service: service,
                              device: files.documents(for: game, account: accountID),
                              solo: files.soloSave(for: game, account: accountID))
    }
}
