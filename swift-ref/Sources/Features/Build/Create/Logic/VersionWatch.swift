import Foundation

/// Notices the next version that somebody else sends to a game, while a person waits for it.
struct VersionWatch {
    let game: String
    let api: OnvoAPI
    /// The newest version of the first look. Later ones are news.
    private var known: Int?

    init(game: String, api: OnvoAPI) {
        self.game = game
        self.api = api
    }

    /// - Returns: the new version, or nil when there is none or nobody answers.
    mutating func look() async -> Int? {
        let latest: Int
        do {
            // The project itself, because the list of agents tells no version for one that may do everything.
            latest = try await GameSender(api: api).draft(game).latest
        } catch let error as APIError where error.httpStatus == 404 {
            // The agent has not made the game yet.
            latest = 0
        } catch {
            return nil
        }
        guard let before = known else {
            known = latest
            return nil
        }
        guard latest > before else { return nil }
        known = latest
        return latest
    }
}
