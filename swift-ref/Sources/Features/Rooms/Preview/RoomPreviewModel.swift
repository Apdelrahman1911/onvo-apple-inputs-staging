import Foundation
import Observation
import OnvoPlay

/// Everything one room shows before somebody enters it.
@MainActor @Observable
final class RoomPreviewModel {
    let target: RoomTarget
    private(set) var game: Game?
    /// The newest facts. The first ones come from the card that was tapped.
    private(set) var room: Room?
    /// The room answered itself, so these facts are complete.
    private(set) var listing: RoomListing?
    private(set) var isGone = false
    /// The facts on screen may be old.
    private(set) var problem: RoomProblem?
    private(set) var others: [RoomItem] = []
    /// Those who show themselves. Nil when nobody said anything about them.
    var people: [RoomFace]? { board.faces[target.id] ?? target.people }

    var code = "" {
        didSet {
            guard code != oldValue, hasWrongCode else { return }
            hasWrongCode = false
            refusal = nil
        }
    }
    var isAnonymous = false
    /// How a guest or a hidden player wants to be called. Without one the seat gets a number.
    var nickname = "" { didSet { if nickname != oldValue { hasWrongNickname = false } } }
    private(set) var hasWrongNickname = false
    private(set) var hasWrongCode = false
    /// Too many tries. The service listens again at this time.
    private(set) var blockedUntil: Date?
    /// Why the last try failed.
    private(set) var refusal: String?
    /// The room asks for a country, and the profile of this member names none.
    private(set) var missesCountry = false
    /// A private room of a game for members. Guests learn nothing about it.
    private(set) var needsAccount = false

    @ObservationIgnored private let board: RoomBoard
    @ObservationIgnored private var hasFreshGame = false
    /// How many people were there when the directory was asked for them.
    @ObservationIgnored private var counted: Int?
    /// An answer that was overtaken by a newer question is dropped.
    @ObservationIgnored private var turn = 0

    static let tryLaterPause: TimeInterval = 30

    init(target: RoomTarget, board: RoomBoard) {
        self.target = target
        self.board = board
        game = target.game.card
        room = target.room
    }

    var goal: RoomEntrance.Goal { RoomEntrance.Goal(game: target.game.id, room: target.id) }
    var isBlocked: Bool { blockedUntil.map { $0 > .now } ?? false }
    /// Nothing is known yet besides two addresses.
    var isChecking: Bool { room == nil && !isGone && !needsAccount }

    func action(isMember: Bool, isInside: Bool, now: Date = .now) -> RoomAction? {
        if isInside { return .back }
        if isGone { return .gone }
        if needsAccount, !isMember { return .signIn }
        guard let room, let game else { return nil }
        return RoomAction(room, claimsSeat: listing?.claimOwner == true, resumesSeat: listing?.resumeGame == true,
                          hostReturn: listing?.hostReturnAt.map { Date(timeIntervalSince1970: $0 / 1000) },
                          gameAllowsGuests: game.allowsGuests, isMember: isMember, isInside: false, now: now)
    }

    /// The code belongs to the facts of the room, but the host does not need it.
    func needsCode(_ action: RoomAction?) -> Bool {
        guard room?.requiresCode == true, let action else { return false }
        return !action.isOwnSeat && action != .back && action != .signIn
    }

    // MARK: Reading

    func refresh(isMember: Bool) async {
        turn += 1
        let current = turn
        do {
            let game = try await loadGame()
            if !isMember, !game.allowsGuests { return await readPublicList(game) }
            let answer: RoomListing
            do {
                answer = try await board.info(target.id, of: game, isMember: isMember)
            } catch let error as APIError where error.rawCode == "conflict" && !hasFreshGame {
                // The creator published a new release after the card was read.
                hasFreshGame = true
                self.game = try await board.card(target.game, isFresh: true)
                return await refresh(isMember: isMember)
            }
            guard !Task.isCancelled, current == turn else { return }
            // The name this seat was reserved with, for its owner to keep or change.
            if listing?.claimAnonymous != true, let reserved = answer.guestName, nickname.isEmpty { nickname = reserved }
            // The host may have picked another game since this invitation. The page is about that one then.
            if let next = answer.game, next != game.id { await follow(to: next) }
            listing = answer
            show(Room(answer))
            isGone = false
            needsAccount = false
            problem = nil
            await readPeople(of: self.game ?? game)
        } catch {
            guard APIError.shown(error) != nil, !Task.isCancelled, current == turn else { return }
            await failed(RoomProblem(error), isMember: isMember)
        }
    }

    private func follow(to id: String) async {
        guard let next = try? await board.card(GameTarget(id: id)) else { return }
        withOnvoAnimation(OnvoMotion.fade) { game = next }
    }

    /// A room answers with numbers alone. Its people are in the directory, as long as it is listed.
    private func readPeople(of game: Game) async {
        guard let room, room.listed, !room.requiresCode, !game.isLink, counted != room.occupied else { return }
        counted = room.occupied
        await board.refresh(game.id)
    }

    private func show(_ next: Room) {
        // "The room is full" is over once a seat is free.
        if let room, !room.hasOpenSeat, next.hasOpenSeat { refusal = nil }
        withOnvoAnimation(OnvoMotion.control) { room = next }
    }

    private func failed(_ problem: RoomProblem, isMember: Bool) async {
        switch problem {
        case .gone:
            withOnvoAnimation { isGone = true }
            self.problem = nil
            await loadOthers(isMember: isMember)
        case .tooOften:
            // The next round is soon enough.
            break
        case .needsAccount:
            self.problem = nil
            needsAccount = true
        case .offline, .unreachable:
            self.problem = problem
        }
    }

    /// Guests get no answer from the room itself in a game for members. The public list has to do.
    private func readPublicList(_ game: Game) async {
        await board.refresh(game.id)
        guard !Task.isCancelled else { return }
        switch board.rooms[game.id] ?? .idle {
        case .idle, .loading:
            break
        case .failed(let error):
            await failed(RoomProblem(error), isMember: false)
        case .loaded(let list):
            problem = nil
            if let found = list.first(where: { $0.id == target.id }) {
                show(found)
                (isGone, needsAccount) = (false, false)
            } else if room == nil {
                needsAccount = true
            } else {
                // It was public a moment ago.
                await failed(.gone, isMember: false)
            }
        }
    }

    private func loadGame() async throws -> Game {
        if let game { return game }
        let loaded = try await board.card(target.game)
        withOnvoAnimation(OnvoMotion.fade) { game = loaded }
        return loaded
    }

    /// Where to go instead.
    private func loadOthers(isMember: Bool) async {
        guard let game else { return }
        await board.refresh(game.id)
        let open = (board.rooms[game.id]?.value ?? []).filter {
            $0.id != target.id && $0.hasOpenSeat && (isMember || (game.allowsGuests && $0.allowGuests))
        }
        others = Array(RoomItem.arranged(open.map { RoomItem(game: game, room: $0, people: board.faces[$0.id]) }).prefix(3))
    }

    // MARK: Entering

    func asksForNickname(_ action: RoomAction, isMember: Bool) -> Bool {
        action.asksForNickname(isHidden: !isMember || isAnonymous, reservesHiddenSeat: listing?.claimAnonymous == true)
    }

    /// A name the service would refuse is named before anything is sent.
    func checkNickname(_ action: RoomAction, isMember: Bool) -> Bool {
        hasWrongNickname = asksForNickname(action, isMember: isMember) && !RoomDraft.isNickname(nickname)
        return !hasWrongNickname
    }

    func options(_ action: RoomAction, isMember: Bool) -> RoomJoinOptions {
        RoomJoinOptions(anonymous: isMember && isAnonymous && !action.isOwnSeat ? true : nil,
                        guestName: asksForNickname(action, isMember: isMember) ? RoomNickname.cleaned(nickname) : nil,
                        code: needsCode(action) ? code : nil)
    }

    func startsTrying() {
        refusal = nil
        hasWrongCode = false
        missesCountry = false
    }

    /// - Returns: whether the code has to be typed again.
    func refused(_ refusal: RoomEntrance.Refusal) -> Bool {
        self.refusal = refusal.text
        switch refusal.code {
        case "bad_code":
            hasWrongCode = true
            return true
        case "try_later":
            // The button says it, with the time.
            self.refusal = nil
            blockedUntil = .now.addingTimeInterval(Self.tryLaterPause)
        default:
            break
        }
        return false
    }

    /// Only an empty country can be filled in. Nobody is asked to change theirs.
    func checkCountry(of member: String?) async {
        guard let member, room?.allowedCountries.isEmpty == false else { return }
        guard let profile = try? await board.api.users.profile(idOrUsername: member) else { return }
        missesCountry = profile.country?.isEmpty ?? true
    }

    func unblock() { blockedUntil = nil }
}
