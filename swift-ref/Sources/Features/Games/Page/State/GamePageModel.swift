import Foundation
import Observation

/// One game page: the card, its creator, the member's vote and more games to go on with.
/// Rooms are in `RoomBoard`, saved games, votes and pins in `GameChoices`, who follows whom in
/// `Relationships`, the conversation in `replies`.
@MainActor @Observable
final class GamePageModel {
    enum Phase {
        case loading
        case ready
        /// Unpublished, a link that was turned off, or a wrong address.
        case gone
        case failed(APIError)
    }

    /// What happened outside of the place that was tapped. The screen puts it into words.
    enum Notice {
        case updated
        case rateFailed(any Error)
        case blocked
        case blockFailed(Relationships.Outcome)
        case pinned(Bool)
        case pinFailed(any Error)
    }

    /// The state of this login. A guest who signs in on the page gets another one.
    struct Login {
        let choices: GameChoices
        let people: Relationships
        let rooms: RoomBoard
        let user: Status.User?
    }

    let id: String
    let replies: RepliesModel
    private(set) var phase = Phase.loading
    private(set) var game: Game?
    /// Other games of the creator, or new ones when there are none.
    private(set) var moreGames: [Game] = []
    private(set) var areMoreFromCreator = false
    private(set) var login: Login?

    /// The vote the numbers on the page contain while the server has not answered. Outer nil otherwise.
    private var ownVote: Int??

    @ObservationIgnored var onNotice: (Notice) -> Void = { _ in }
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private var votesOnTheirWay = 0
    @ObservationIgnored private var hasServerCard = false
    /// Grows with every change of votes and replies made here. An answer that was already on its
    /// way must not put the old numbers back.
    @ObservationIgnored private var numberEdits = 0
    /// Requests for the card. A slow answer must not replace the one to a later question.
    @ObservationIgnored private var cardsAsked = 0
    @ObservationIgnored private var cardShown = 0

    var isLink: Bool { GameID.isLink(id) }

    init(game id: String, card: Game?, api: OnvoAPI, sleep: @escaping Sleep = Pause.real) {
        self.id = id
        self.api = api
        self.sleep = sleep
        replies = RepliesModel(game: id, api: api)
        // A link may have been turned off since its card was loaded.
        if let card, !GameID.isLink(id) {
            game = card
            phase = .ready
        }
        replies.onCount = { [weak self] change in
            guard let self, let count = game?.replyCount else { return }
            numberEdits += 1
            game?.replyCount = max(0, count + change)
        }
    }

    // MARK: Loading

    /// Runs on every appearance and again after a sign-in on this page.
    func start(_ login: Login) async {
        take(login)
        await load()
    }

    /// For the full list of replies: the card only tells who made the game.
    func startReplies(_ login: Login) async {
        take(login)
        async let conversation: Void = loadReplies()
        if game == nil { await refreshCard() }
        await conversation
    }

    private func take(_ login: Login) {
        if let before = self.login, before.choices !== login.choices { forgetViewer() }
        self.login = login
        replies.onDraft = { [id, weak choices = login.choices] in choices?.keep($0, for: id) }
        // The full list and this page take turns with one text.
        replies.restore(login.choices.draft(for: id))
        replies.author = login.user.flatMap(Author.init(user:))
    }

    private func forgetViewer() {
        ownVote = nil
        replies.forgetViewer()
    }

    func load() async {
        if case .failed = phase { phase = .loading }
        await showSaved()
        let painted = game
        async let card: Bool = refreshCard()
        async let conversation: Void = loadReplies()
        if let painted { await loadSurroundings(of: painted) }
        _ = await card
        if painted == nil, let game { await loadSurroundings(of: game) }
        await conversation
    }

    private func loadReplies() async {
        // Nothing of this exists behind a link.
        if !isLink { await replies.refresh() }
    }

    private func loadSurroundings(of game: Game) async {
        async let rooms: Void = refreshRooms()
        async let creator: Void = learnCreator(of: game)
        async let more: Void = loadMore(like: game)
        _ = await (rooms, creator, more)
    }

    /// Keeps the page fresh while somebody looks at it. The screen cancels it otherwise.
    func watch() async {
        var pause = 10
        while !Task.isCancelled {
            try? await sleep(.seconds(pause))
            if Task.isCancelled { return }
            if case .gone = phase { return }
            guard game != nil else {
                await load()
                pause = min(pause * 2, 60)
                continue
            }
            async let rooms: Void = refreshRooms()
            // Without the cache, a lost connection is noticed and nothing is written every time.
            pause = await refreshCard(cache: false) ? 10 : min(pause * 2, 60)
            await rooms
        }
    }

    @discardableResult
    private func refreshCard(cache: Bool = true) async -> Bool {
        let edits = numberEdits
        cardsAsked += 1
        let question = cardsAsked
        do {
            let fresh = cache ? try await api.games.freshCard(id) : try await api.games.card(id, cache: false)
            guard question > cardShown else { return true }
            cardShown = question
            show(fresh, keepsNumbers: edits != numberEdits || votesOnTheirWay > 0)
            return true
        } catch {
            guard let error = APIError.shown(error) else { return true }
            if error.httpStatus == 404 {
                guard question > cardShown else { return true }
                cardShown = question
                phase = .gone
                login?.choices.setAvailable(false, game: id)
            } else {
                await showSaved()
                if game == nil { phase = .failed(error) }
            }
            return false
        }
    }

    /// Not `show`: what the phone kept says nothing about the release that is live now.
    private func showSaved() async {
        guard game == nil, let known = await api.games.savedCard(id), game == nil else { return }
        game = known
        phase = .ready
    }

    private func show(_ fresh: Game, keepsNumbers: Bool) {
        var next = fresh
        if let game {
            if keepsNumbers {
                next.ratingAverage = game.ratingAverage
                next.ratingCount = game.ratingCount
                next.ratingDistribution = game.ratingDistribution
                next.replyCount = game.replyCount
            }
            // The card that opened the page may be from yesterday. That is no news.
            if hasServerCard, fresh.version > game.version { onNotice(.updated) }
        }
        hasServerCard = true
        login?.choices.setAvailable(true, game: id)
        if game != next { game = next }
        phase = .ready
    }

    private func refreshRooms() async {
        // The server refuses the question for a game without rooms.
        guard let game, game.online, let login else { return }
        await login.rooms.refresh(game.id)
    }

    private func loadMore(like game: Game) async {
        guard !isLink, moreGames.isEmpty else { return }
        let own = try? await api.games.list(GameQuery(creator: game.creator), limit: 7).items.filter { $0.id != id }
        if let own, !own.isEmpty {
            (moreGames, areMoreFromCreator) = (own, true)
            return
        }
        let newest = (try? await api.games.list(limit: 4).items) ?? []
        moreGames = Array(newest.filter { $0.id != id && login?.choices.hides($0) != true }.prefix(3))
        areMoreFromCreator = false
    }

    // MARK: Who is looking

    var isCreator: Bool {
        guard let user = login?.user else { return false }
        return user.id == game?.creatorProfile.id || replies.viewer?.isCreator == true
    }

    // MARK: Rating

    /// Nil until the server said what this member voted.
    var canRate: Bool { replies.viewer != nil && !isCreator }

    var vote: Int? {
        if let ownVote { return ownVote }
        return storedVote
    }

    private var storedVote: Int? {
        if let known = login?.choices.vote(for: id) { return known }
        return replies.viewer?.rating
    }

    func rate(_ stars: Int?) {
        guard canRate, stars != vote, let choices = login?.choices else { return }
        let old = storedVote
        votesOnTheirWay += 1
        countVote(stars)
        Task {
            let error = await choices.setVote(stars, game: id, replacing: old)
            numberEdits += 1
            votesOnTheirWay -= 1
            // Several quick taps end together. The last one speaks for all of them.
            guard votesOnTheirWay == 0 else { return }
            if let error {
                countVote(storedVote)
                onNotice(.rateFailed(error))
            }
            ownVote = nil
            // The server knows better who made this game.
            if (error as? APIError)?.httpStatus == 403 { await refreshCard() }
        }
    }

    private func countVote(_ stars: Int?) {
        numberEdits += 1
        game?.replaceVote(vote, with: stars)
        ownVote = .some(stars)
    }

    // MARK: The creator

    /// Whether the maker is blocked, for the menu of the page.
    private func learnCreator(of game: Game) async {
        guard let login, login.user != nil, !isCreator else { return }
        let creator = game.creatorProfile.id
        let moment = login.people.moment
        guard let profile = try? await api.users.profile(idOrUsername: creator) else { return }
        login.people.learn(creator, follow: profile.follow, isBlocked: profile.isMuted, since: moment)
    }

    var isBlocked: Bool {
        guard let game else { return false }
        return login?.people.isBlocked(game.creatorProfile.id) ?? false
    }

    func setBlocked(_ block: Bool) {
        guard let login, let creator = game?.creatorProfile.id else { return }
        Task {
            let outcome = await login.people.setBlocked(block, user: creator)
            guard outcome == .done else {
                if outcome != .busy, outcome != .cancelled { onNotice(.blockFailed(outcome)) }
                return
            }
            if block { onNotice(.blocked) }
            // Lists leave the games of this person out from now on.
            await login.choices.loadBlocked()
            await replies.refresh()
        }
    }

    // MARK: Pin

    var isPinned: Bool {
        guard let game else { return false }
        return login?.choices.isPinned(game) ?? game.pinned
    }

    func togglePin() {
        guard let game, let choices = login?.choices else { return }
        let value = !choices.isPinned(game)
        Task {
            if let error = await choices.setPinned(value, game: game) {
                onNotice(.pinFailed(error))
            } else if choices.isPinned(game) == value {
                onNotice(.pinned(value))
            }
        }
    }
}

extension Author {
    /// The member as the author of something they just wrote.
    fileprivate init?(user: Status.User) {
        guard let username = user.username else { return nil }
        self.init(id: user.id, username: username, displayName: user.displayName, avatarUrl: user.avatarUrl,
                  isVerified: user.isVerified)
    }
}
