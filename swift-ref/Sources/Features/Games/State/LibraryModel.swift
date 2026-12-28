import Foundation
import Observation

/// The two shelves of a member, and a few games for somebody whose shelf is empty.
@MainActor @Observable
final class LibraryModel {
    let saved: GameListModel
    let played: GameListModel
    let suggestions: GameShelf
    @ObservationIgnored private var knownPlays: [String] = []

    init(saved: GameListModel, played: GameListModel, suggestions: PageSource<Game>) {
        self.saved = saved
        self.played = played
        self.suggestions = GameShelf(suggestions)
    }

    convenience init(api: OnvoAPI) {
        self.init(saved: GameListModel(.saved, api: api), played: GameListModel(.played, api: api),
                  suggestions: api.games.source())
    }

    func list(_ shelf: AppLink.LibraryShelf) -> GameListModel { shelf == .saved ? saved : played }

    /// For every visit. `plays` tells whether something was played since the last one.
    func open(_ shelf: AppLink.LibraryShelf, plays: [String]) async {
        let list = list(shelf)
        if shelf == .played, plays != knownPlays {
            await list.refresh()
            if !Task.isCancelled { knownPlays = plays }
        } else {
            await list.open()
        }
        await suggest()
    }

    /// Also when the last saved game was just removed.
    func suggest() async {
        if saved.list.isEmpty, !suggestions.isSettled { await suggestions.load() }
    }
}
