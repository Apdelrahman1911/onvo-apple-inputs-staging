import Foundation
import Observation
import OnvoPlay

/// The way into a room: the form for a new one, an invitation, and the public rooms.
@MainActor @Observable
final class RoomEntryModel {
    /// A room that was picked but not entered yet.
    struct Invite: Equatable {
        let id: String
        /// What the list or the room itself last said.
        var room: RoomListing?
        /// Set when the room did not answer.
        var failure: String?
    }

    enum Rooms: Equatable {
        case loading
        case loaded([RoomListing])
        case failed
    }

    var draft: RoomDraft
    private(set) var invite: Invite?
    var inviteCode = ""
    var isAnonymous = false
    /// How a guest or a hidden player wants to be called. Without one the seat gets a number.
    var nickname = ""
    private(set) var rooms: Rooms = .loading
    private(set) var benefits: RoomBenefits?
    /// A mistake found before anything was sent.
    private(set) var formError: String?
    /// The refusal belongs to a room that is not on screen any more.
    private var hidesRefusal = false

    @ObservationIgnored private let session: PlaySession

    init(session: PlaySession) {
        self.session = session
        let game = session.game
        draft = RoomDraft(limits: .init(title: PlayerText.title(of: game), capacity: game.capacity,
                                        minPlayers: game.minPlayers, allowsGuests: game.guests))
    }

    /// The last refusal, in words. It stays until the next try or another room.
    var error: String? { formError ?? refusal.map { PlayerText.error($0) } }
    var needsSignIn: Bool { refusal.map { PlayerWords.needsSignIn($0.code) } ?? false }
    private var refusal: PlayError? { hidesRefusal ? nil : session.entryError }

    // MARK: Creating

    func create() {
        guard draft.isCodeValid else {
            formError = tr("player.entry.codeInvalid")
            Haptics.play(.failure)
            return
        }
        guard !isAnonymous || isNicknameValid else { return refuseNickname() }
        clearErrors()
        var draft = draft
        draft.anonymous = isAnonymous
        draft.nickname = RoomNickname.cleaned(nickname)
        session.createRoom(draft.options(voiceIncluded: benefits?.voiceIncluded, suffix: RoomDraft.randomSuffix()))
    }

    /// The plan only explains the options. Creating works without it.
    /// - Parameter isRefresh: the plan may have changed since the last answer.
    func loadBenefits(isRefresh: Bool = false) async {
        guard benefits == nil || isRefresh, let loaded = try? await session.benefits() else { return }
        benefits = loaded
    }

    // MARK: Invitation

    func open(_ room: RoomListing) {
        show(Invite(id: room.id, room: room))
    }

    func open(roomID: String) {
        show(Invite(id: roomID))
    }

    func forgetInvite() { show(nil) }

    private func show(_ next: Invite?) {
        invite = next
        inviteCode = ""
        formError = nil
        hidesRefusal = true
    }

    /// Before a new try.
    private func clearErrors() {
        formError = nil
        hidesRefusal = false
    }

    func gate(now: Date) -> InviteGate {
        InviteGate(room: invite?.room, hasAccount: session.hasAccount, now: now)
    }

    /// The room goes on with another game than the one that runs here. Its own page leads in.
    var elsewhere: AppLink? {
        guard let invite, let game = invite.room?.game, game != session.game.id else { return nil }
        return .room(game: game, id: invite.id)
    }

    func refreshInvite() async {
        guard let id = invite?.id else { return }
        do {
            let room = try await session.roomInfo(id)
            guard invite?.id == id else { return }
            // The name this seat was reserved with, for its owner to keep or change.
            if invite?.room?.claimAnonymous != true, let reserved = room.guestName, nickname.isEmpty { nickname = reserved }
            invite?.room = room
            invite?.failure = nil
        } catch {
            guard invite?.id == id, !Task.isCancelled else { return }
            invite?.failure = PlayerText.error(error)
        }
    }

    func join() {
        guard let invite else { return }
        let owner = invite.room?.holdsOwnSeat == true
        let code = inviteCode.trimmingCharacters(in: .whitespaces)
        if invite.room?.requiresCode == true, !owner, !RoomCode.isValid(code) {
            formError = tr("player.entry.codeInvalid")
            Haptics.play(.failure)
            return
        }
        let hasNickname = asksForNickname
        guard !hasNickname || isNicknameValid else { return refuseNickname() }
        clearErrors()
        let name = hasNickname ? RoomNickname.cleaned(nickname) : nil
        // The owner takes back their own seat as they left it.
        session.joinRoom(invite.id, options: owner ? RoomJoinOptions(guestName: name) : RoomJoinOptions(
            anonymous: isAnonymous && session.hasAccount ? true : nil, guestName: name, code: code.isEmpty ? nil : code))
    }

    // MARK: Nickname

    /// Whether this player enters the invited room without a profile. The seat of a host who was
    /// already there keeps its name.
    var asksForNickname: Bool {
        guard let room = invite?.room, room.holdsOwnSeat else { return !session.hasAccount || isAnonymous }
        return room.claimAnonymous == true && room.hostReturnAt == nil && room.resumeGame != true
    }

    private var isNicknameValid: Bool {
        RoomDraft.isNickname(nickname)
    }

    private func refuseNickname() {
        formError = PlayerText.error(PlayError("invalid_guest_name"))
        Haptics.play(.failure)
    }

    // MARK: Public rooms

    var loadedRooms: [RoomListing]? {
        if case .loaded(let list) = rooms { list } else { nil }
    }

    /// Rows that are already there stay until the new ones arrive.
    func refreshRooms() async {
        do {
            let list = try await session.publicRooms()
            guard rooms != .loaded(list) else { return }
            rooms = .loaded(list)
        } catch {
            guard !Task.isCancelled else { return }
            if case .loaded = rooms { return }
            rooms = .failed
        }
    }

    // MARK: Pasted links

    enum Pasted: Equatable { case room, elsewhere(AppLink), invalid }

    /// Reads an invitation from the clipboard. Only addresses of ONVO count.
    func paste(_ text: String) -> Pasted {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let link = AppLink(url, site: OnvoConfig.webBaseURL),
              case .room(let game, let id) = link else {
            formError = tr("player.entry.pasteInvalid")
            return .invalid
        }
        guard game == session.game.id else { return .elsewhere(link) }
        open(roomID: id)
        return .room
    }
}
