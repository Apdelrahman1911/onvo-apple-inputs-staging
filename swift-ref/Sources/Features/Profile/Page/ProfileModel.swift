import Foundation
import Observation

/// One open profile: the person, their games and their lists.
@MainActor @Observable
final class ProfileModel {
    let target: ProfileTarget
    private(set) var state = LoadState<Profile>.idle
    let games: PagedList<Game>
    private(set) var suggested: SuggestedPeople?
    let ask: AskModel

    private var feeds: [ProfileTab: PostListModel] = [:]
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let reads: ProfileReads
    @ObservationIgnored private var gamesOf: String?
    @ObservationIgnored private var request = 0

    init(target: ProfileTarget, api: OnvoAPI) {
        self.target = target
        self.api = api
        reads = ProfileReads(client: api.client)
        ask = AskModel(api: api)
        // The real list starts once the username is known.
        games = PagedList(PageSource { _ in ListPage(items: []) }, prefetchDistance: 4)
    }

    var profile: Profile? { state.value }

    /// The loaded profile with what was tapped in this session since.
    func profile(with people: Relationships) -> Profile? {
        guard var profile else { return nil }
        profile.apply(people.follow(profile.id, loaded: profile.follow))
        profile.isMuted = people.isBlocked(profile.id, loaded: profile.isMuted)
        return profile
    }

    // MARK: Loading

    /// Runs on every appearance, because followers change without any event.
    func load(viewer: String?, people: Relationships) async {
        request += 1
        let current = request
        if profile == nil {
            if case .failed = state { state = .idle }
            state.begin()
            if let saved = await reads.savedProfile(target.handle), current == request, profile == nil {
                show(saved, viewer: viewer)
            }
        }
        async let profile: Void = loadProfile(current, viewer: viewer, people: people)
        // A number is an account, and games are found by name only.
        if let name = target.author?.username ?? (target.handle.allSatisfy(\.isNumber) ? nil : target.handle) {
            async let games: Void = loadGames(of: name)
            _ = await (profile, games)
        } else {
            await profile
        }
    }

    private func loadProfile(_ current: Int, viewer: String?, people: Relationships, isRetry: Bool = false) async {
        let moment = people.moment
        do {
            let reading = try await reads.profile(target.handle)
            let answer = reading.value
            guard current == request else { return }
            // What the phone had saved says nothing new.
            if reading.failure == nil {
                people.learn(answer.id, follow: answer.follow, isBlocked: answer.isMuted, since: moment)
            }
            show(answer, viewer: viewer)
            if answer.status == .active { await loadGames(of: answer.username) }
        } catch {
            guard current == request, let shown = APIError.shown(error) else { return }
            if shown.httpStatus == 429, !isRetry {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, current == request else { return }
                return await loadProfile(current, viewer: viewer, people: people, isRetry: true)
            }
            // A page that is gone must not stay on screen. Any other failure keeps it.
            if [403, 404, 410].contains(shown.httpStatus) { state = .failed(shown) } else { state.finish(.failure(shown)) }
        }
    }

    private func show(_ answer: Profile, viewer: String?) {
        var answer = answer
        answer.isSelf = answer.id == viewer
        if feeds.isEmpty { openFeeds(of: answer.id) }
        state = .loaded(answer)
    }

    private func loadGames(of username: String) async {
        if gamesOf?.caseInsensitiveCompare(username) == .orderedSame {
            await games.load()
        } else {
            gamesOf = username
            await games.change(to: api.games.source(GameQuery(creator: username)))
        }
    }

    func refresh(_ tab: ProfileTab, viewer: String?, people: Relationships) async {
        async let person: Void = load(viewer: viewer, people: people)
        async let shelf: Void = refreshGames()
        async let posts: Void = refreshFeed(tab, people: people)
        _ = await (person, shelf, posts)
    }

    private func refreshGames() async {
        if gamesOf != nil { await games.refresh() }
    }

    private func refreshFeed(_ tab: ProfileTab, people: Relationships) async {
        if profile(with: people)?.access == .open { await feeds[tab]?.refresh() }
    }

    // MARK: Lists

    func feed(_ tab: ProfileTab) -> PostListModel? { feeds[tab] }

    /// They load when their tab is opened.
    private func openFeeds(of user: String) {
        let reads = reads
        feeds = [
            .posts: PostListModel(.profile(userID: user)) { _ in reads.posts(user) },
            // A new post belongs to the first list only, which is what the context decides.
            .saved: PostListModel(.bookmarks) { _ in reads.saved() },
        ]
    }

    /// The account became private or blocked: nothing of it stays, here or on the device.
    func closeContent(people: Relationships) async {
        suggested = nil
        guard let id = profile?.id else { return }
        openFeeds(of: id)
        // The page closes with the tap. Asked before the server knows, it would hand out
        // everything once more, and a refusal opens the page again.
        guard await isSettled(id, people), profile(with: people)?.access != .open else { return }
        await reads.replaceSavedContent(of: id)
    }

    /// Unblocked or let in. What was asked for before the server knew is empty, so it is asked again.
    func openContent(_ tab: ProfileTab, viewer: String?, people: Relationships) async {
        guard let id = profile?.id, await isSettled(id, people), profile(with: people)?.access == .open else { return }
        await refresh(tab, viewer: viewer, people: people)
    }

    /// Waits for a tap that is still on its way to the server. False when the page has gone.
    private func isSettled(_ id: String, _ people: Relationships) async -> Bool {
        while people.isBusy(id) {
            guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return false }
        }
        return true
    }

    // MARK: People like this one

    func loadSuggested() async {
        guard suggested == nil, let id = profile?.id else { return }
        suggested = await SuggestedPeople.load(similarTo: id, api: api)
    }
}
