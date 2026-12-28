import Foundation
import Observation

/// The games to choose from, for a post, a story, a chat or a room.
@MainActor @Observable
final class GamePickerModel {
    enum Section: Hashable { case games, invite, rooms }

    private(set) var section: Section
    private(set) var text = ""
    let games: PagedList<Game>
    /// Pages that were loaded only because the ones before held no game with rooms.
    @ObservationIgnored private var extraPages = 0
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let debounce = Debouncer(delay: .milliseconds(180))
    private static let mostExtraPages = 5
    private static let oneScreen = 8

    init(api: OnvoAPI, first section: Section = .games) {
        self.api = api
        self.section = section
        games = PagedList(api.games.source(Self.query("", section)))
    }

    /// The section, for the control that switches it.
    var choice: Section {
        get { section }
        set { show(newValue) }
    }

    /// What belongs into the section. The server sorts out games for one only in a search, and a
    /// pasted address can name any game.
    var visible: [Game] {
        switch section {
        case .games: games.items
        case .invite: games.items.filter(\.isMultiplayer)
        case .rooms: games.items.filter { ($0.publicRooms ?? 0) > 0 }
        }
    }

    /// Still looking, so an empty list says nothing yet.
    var isSearching: Bool {
        if case .loaded = games.phase { return section == .rooms && visible.isEmpty && games.isLoadingMore }
        if case .failed = games.phase { return false }
        return true
    }

    func load() async {
        await games.load()
        await fill()
    }

    func show(_ next: Section) {
        guard next != section else { return }
        // Solo games are in the first section only. The other two share one list.
        let isSameList = section != .games && next != .games
        section = next
        extraPages = 0
        Task {
            if !isSameList { await games.change(to: source) }
            await fill()
        }
    }

    func search(_ next: String) {
        // An address is longer than any title, and half of one leads nowhere.
        let next = Self.linkedGame(in: next) == nil ? String(next.prefix(GameLimits.search)) : next
        guard next != text else { return }
        text = next
        debounce { [weak self] in
            guard let self else { return }
            extraPages = 0
            await games.change(to: source)
            await fill()
        }
    }

    private var source: PageSource<Game> {
        guard let game = Self.linkedGame(in: text) else { return api.games.source(Self.query(text, section)) }
        return PageSource { [api] _ in ListPage(items: try await api.games.cards([game])) }
    }

    /// Somebody pasted the address of a game instead of its name.
    static func linkedGame(in text: String) -> String? {
        guard text.contains("/"), let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let link = AppLink(url, site: OnvoConfig.webBaseURL) else { return nil }
        switch link {
        case .game(let id), .play(let id), .remix(let id), .gameReplies(let id, _), .createRoom(let id), .room(let id, _): return id
        default: return nil
        }
    }

    private static func query(_ text: String, _ section: Section) -> GameQuery {
        GameQuery(text: text, mode: section == .games ? .all : .online)
    }

    /// The server can not filter by rooms, so a page can hold none that belong here.
    private func fill() async {
        while section == .rooms, visible.count < Self.oneScreen, games.hasMore, games.moreError == nil, extraPages < Self.mostExtraPages {
            extraPages += 1
            await games.loadMore()
        }
    }
}
