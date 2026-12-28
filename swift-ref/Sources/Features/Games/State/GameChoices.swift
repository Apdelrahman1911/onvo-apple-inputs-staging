import Foundation
import Observation

/// What this person changed about games: saved, voted, pinned, creators they do not want to see.
///
/// Store, library, game page, chats and profile read it, so a bookmark is never on in one place
/// and off in another. A value here wins over the one a card was loaded with.
///
/// After a guest signs in there is a new one. Actions that wait for the sign-in have to ask
/// `AppModel.session` for it when they run.
@MainActor @Observable
final class GameChoices {
    private let saves: ChoiceBoard<Bool>
    private let votes: ChoiceBoard<Int?>
    private let pins: ChoiceBoard<Pin>
    /// By creator, as the server said it last.
    private var lists: [String: [GamePin]] = [:]
    /// Games whose pin is on its way to the server.
    private var pinning: [String: Int] = [:]
    @ObservationIgnored private var turns = 0

    private struct Pin: Equatable {
        let isOn: Bool
        /// Nil puts the game first and leaves its words alone.
        var note: String?
        /// Pinning a game again is a change too.
        var turn = 0
    }

    /// Usernames in lower case.
    private(set) var blockedCreators: Set<String> = []
    private var blockedAccounts: Set<String> = []
    /// Games that answered "not found" while their card was still on screen somewhere.
    private(set) var unavailable: Set<String> = []
    /// The games played in this session, newest first.
    private(set) var justPlayed: [String] = []

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let unsent: UnsentReplies

    init(api: OnvoAPI, unsent: UnsentReplies = UnsentReplies(), sleep: @escaping Sleep = Pause.real) {
        self.api = api
        self.unsent = unsent
        saves = ChoiceBoard(sleep: sleep) { try await api.library.setSaved($1, game: $0) }
        votes = ChoiceBoard(sleep: sleep) { try await api.ratings.set($1, game: $0) }
        let answered = PinAnswers()
        pinAnswers = answered
        pins = ChoiceBoard(sleep: sleep) { game, pin in
            answered.lists[game] = try await api.games.setPinned(pin.isOn, note: pin.note, game: game)
        }
    }

    @ObservationIgnored private let pinAnswers: PinAnswers

    // MARK: Saved

    func isSaved(_ game: Game) -> Bool { saves.shown[game.id] ?? game.saved ?? false }

    /// Only what was changed since the login, by game.
    var savedChanges: [String: Bool] { saves.shown }
    /// Grows whenever the server has stored one of them.
    var storedSaves: Int { saves.stored }

    /// Changes at once. Gives the reason after rolling back.
    func save(_ value: Bool, game: Game) async -> (any Error)? {
        await saves.set(value, for: game.id, loaded: game.saved ?? false)
    }

    /// Changes at once and returns false after rolling back.
    func setSaved(_ value: Bool, game: Game) async -> Bool { await save(value, game: game) == nil }

    // MARK: Votes

    /// The person's own vote, or nil when they have not voted here since the start.
    func vote(for game: String) -> Int?? { votes.shown[game] }

    /// - Parameter old: the vote the server told about, for the first change.
    func setVote(_ stars: Int?, game: String, replacing old: Int?) async -> (any Error)? {
        await votes.set(stars, for: game, loaded: old)
    }

    // MARK: Pinned

    func isPinned(_ game: Game) -> Bool {
        if pinning[game.id] != nil, let pin = pins.shown[game.id] { return pin.isOn }
        if let list = lists[game.creatorProfile.id] { return list.contains { $0.game == game.id } }
        return game.pinned
    }

    /// The words next to a pin.
    func pinNote(_ game: Game) -> String? {
        guard isPinned(game) else { return nil }
        if pinning[game.id] != nil, let note = pins.shown[game.id]?.note { return note.isEmpty ? nil : note }
        if let list = lists[game.creatorProfile.id] { return list.first { $0.game == game.id }?.note ?? nil }
        return game.pinNote
    }

    /// The pinned ones of one creator, in the order of their profile.
    func pinned(among games: [Game]) -> [Game] {
        let on = games.filter(isPinned)
        guard let creator = on.first?.creatorProfile.id, let list = lists[creator] else { return on }
        // One that is just being pinned is not in the list yet, and comes first.
        func place(_ game: Game) -> Int { list.firstIndex { $0.game == game.id } ?? -1 }
        return on.enumerated().sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }.map(\.element)
    }

    /// For the creator only. A new pin comes first, and one too many takes the oldest away.
    ///
    /// - Parameter note: the words next to it. Without it a pinned game moves to the front.
    func setPinned(_ value: Bool, note: String? = nil, game: Game) async -> (any Error)? {
        turns += 1
        pinning[game.id, default: 0] += 1
        defer { pinning[game.id] = pinning[game.id].flatMap { $0 > 1 ? $0 - 1 : nil } }
        let error = await pins.set(Pin(isOn: value, note: note, turn: turns), for: game.id, loaded: Pin(isOn: game.pinned, note: game.pinNote))
        if error == nil, let list = pinAnswers.lists[game.id] { lists[game.creatorProfile.id] = list }
        return error
    }

    // MARK: Creators and games that are not shown

    /// Lists leave these out. The server does not do it.
    func hides(_ game: Game) -> Bool { unavailable.contains(game.id) || isBlocked(game) }

    /// As the server said it last. `Relationships` knows what was tapped since.
    func isBlocked(_ game: Game) -> Bool {
        blockedAccounts.contains(game.creatorProfile.id) || blockedCreators.contains(game.creator.lowercased())
    }

    /// Reads whom this member blocked. Keeps the last answer when it fails.
    func loadBlocked() async {
        guard let rows = try? await api.settings.blocked() else { return }
        let people = rows.filter { !$0.isGuest }
        blockedAccounts = Set(people.compactMap(\.targetUserId))
        blockedCreators = Set(people.compactMap { $0.targetHandle?.drop { $0 == "@" }.lowercased() })
    }

    /// The page of a game found it gone, or found it again.
    func setAvailable(_ isAvailable: Bool, game: String) {
        if isAvailable { unavailable.remove(game) } else { unavailable.insert(game) }
    }

    // MARK: Unsent replies

    /// The game page and its full list of replies show the same unfinished text, and leaving
    /// them does not lose it.
    func draft(for game: String) -> ReplyDraft { unsent.games[game] ?? ReplyDraft() }
    func keep(_ draft: ReplyDraft, for game: String) { unsent.games[game] = draft.text.isEmpty ? nil : draft }

    // MARK: Played

    func played(_ game: String) {
        justPlayed.removeAll { $0 == game }
        justPlayed.insert(game, at: 0)
    }
}

/// What the server answered to the last pin of each game.
@MainActor
private final class PinAnswers {
    var lists: [String: [GamePin]] = [:]
}
