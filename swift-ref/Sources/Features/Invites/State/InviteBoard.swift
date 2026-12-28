import Foundation
import Observation

/// The live state of the invitations on screen, by the message or story they came with,
/// and everything about invitations that has to outlive a screen.
@MainActor @Observable
final class InviteBoard {
    /// What this person did to an invitation of their own. Lists still hold the old card.
    enum Change: Equatable { case room(String), cancelled }

    enum Answer { case accepted, over, failed }

    /// A room that somebody was waiting for.
    struct Opened: Equatable, Identifiable {
        let invite: AnsweredInvite
        let room: String
        var id: InviteSource { invite.id }
    }

    private(set) var invites: [InviteSource: LoadState<RoomInvite>] = [:]
    private(set) var changes: [InviteSource: Change] = [:]
    /// Rooms to tell about, oldest first. Whoever shows one takes it with `showed(_:)`.
    private(set) var opened: [Opened] = []
    /// The first "I'm in" of this login. Its card explains what happens next.
    private(set) var firstAnswer: InviteSource?
    /// Who was invited to a room from here, so that the sheet still waits for them when it opens again.
    private(set) var asked: [String: Set<ChatID>] = [:]
    /// The games behind the cards.
    let games: SharedGames
    /// The room that is being opened for an invitation or a chat.
    var errand: RoomErrand?
    /// How the last errand ended. Whoever tells it takes it.
    var errandResult: RoomErrand.Result?
    @ObservationIgnored var errandTask: Task<Void, Never>?

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored private let file: AnsweredInvitesFile
    @ObservationIgnored let sleep: Sleep
    @ObservationIgnored private var answered: AnsweredInvites?
    @ObservationIgnored private var running: [InviteSource: Task<Void, Never>] = [:]
    @ObservationIgnored private var readAt: [InviteSource: Date] = [:]
    /// Grows with every change made here. An answer from before it is dropped.
    @ObservationIgnored private var marks: [InviteSource: Int] = [:]
    @ObservationIgnored private var changing: Set<InviteSource> = []
    @ObservationIgnored private var restsUntil = Date.distantPast
    @ObservationIgnored private var backoff = Backoff(first: .seconds(12))

    private enum Rules {
        /// For an invitation that comes back on screen.
        static let gap: TimeInterval = 12
        /// For one that this person answered or sent, while it stays on screen. Cards look
        /// every eight seconds, so the news is there within half a minute.
        static let poll: TimeInterval = 22
    }

    init(api: OnvoAPI, file: AnsweredInvitesFile = AnsweredInvitesFile(), sleep: @escaping Sleep = Pause.real) {
        self.api = api
        self.file = file
        self.sleep = sleep
        games = SharedGames(api: api)
    }

    /// The card as it is now, when this person has just changed it.
    func current(_ ref: GameRef, source: InviteSource?) -> GameRef {
        guard let source, let change = changes[source] else { return ref }
        switch change {
        case .cancelled: return ref.with(kind: .game, room: nil)
        case .room(let id): return ref.with(kind: .room, room: id)
        }
    }

    func didAsk(_ chat: ChatID, to room: String) { asked[room, default: []].insert(chat) }

    // MARK: Reading

    /// Reads an invitation now, once for everybody who asks.
    func refresh(_ source: InviteSource) async {
        if let task = running[source] { return await task.value }
        guard Date.now >= restsUntil else { return }
        let task = Task {
            await read(source)
            // Cleared here: whoever waited may go on first, and must be able to ask again.
            running[source] = nil
        }
        running[source] = task
        await task.value
    }

    /// For a card that appeared.
    func appeared(_ source: InviteSource) async {
        if age(of: source) >= Rules.gap { await refresh(source) }
    }

    /// For a card that is still there. Only people with a part in the invitation wait for news.
    func follow(_ source: InviteSource) async {
        // The first look was cancelled, or fell into a rest. It must not wait forever.
        if case .idle = invites[source] ?? .idle { return await refresh(source) }
        guard let invite = invites[source]?.value, invite.interested || invite.owner, age(of: source) >= Rules.poll else { return }
        await refresh(source)
    }

    private func age(of source: InviteSource) -> TimeInterval { readAt[source].map { Date.now.timeIntervalSince($0) } ?? .infinity }

    private func read(_ source: InviteSource) async {
        let mark = marks[source, default: 0]
        if invites[source]?.value == nil { invites[source, default: .idle].begin() }
        do {
            let invite = try await api.invites.state(source)
            backoff.reset()
            readAt[source] = .now
            guard marks[source, default: 0] == mark, !changing.contains(source) else { return }
            invites[source] = .loaded(invite)
            settle(source, invite)
        } catch {
            guard let shown = APIError.shown(error) else {
                // Nobody waits for it any more. The next card starts again.
                if invites[source]?.isLoading == true { invites[source] = .idle }
                return
            }
            readAt[source] = .now
            if shown.httpStatus == 429 {
                restsUntil = .now.addingTimeInterval(backoff.next().seconds)
                // Not an answer about this invitation. The card looks again after the rest.
                if invites[source]?.isLoading == true { invites[source] = .idle }
                return
            }
            guard marks[source, default: 0] == mark, !changing.contains(source) else { return }
            if shown.httpStatus == 404 {
                // An answer, not a failure: the invitation is over.
                invites[source] = .failed(shown)
                forget(source)
            } else {
                invites[source, default: .idle].finish(.failure(shown))
            }
        }
    }

    // MARK: Answering

    /// Shows the answer at once and takes it back when the server does not accept it.
    func setInterested(_ on: Bool, _ source: InviteSource, note: AnsweredInvite) async -> Answer {
        guard var invite = invites[source]?.value, invite.collectsInterest, changing.insert(source).inserted else { return .accepted }
        let before = invite
        invite.setInterested(on)
        invites[source] = .loaded(invite)
        do {
            let stored = try await api.invites.setInterested(on, source)
            finishChange(source)
            invites[source] = .loaded(stored)
            readAt[source] = .now
            if on {
                if firstAnswer == nil { firstAnswer = source }
                answered?.add(note)
                save()
            } else {
                forget(source)
            }
            return .accepted
        } catch {
            finishChange(source)
            invites[source] = .loaded(before)
            // A read that started before the answer may still run. This one has to be newer.
            await running[source]?.value
            await refresh(source)
            let status = (error as? APIError)?.httpStatus
            return status == 404 || status == 409 ? .over : .failed
        }
    }

    private func finishChange(_ source: InviteSource) {
        marks[source, default: 0] += 1
        changing.remove(source)
    }

    // MARK: The sender's side

    /// Gives the invitation a room.
    /// - Parameter isNew: the room has just been opened, and the directory may not know it yet.
    func attach(_ room: String, to source: InviteSource, isNew: Bool = false) async throws(AttachProblem) {
        var pauses = isNew ? RoomErrand.pauses[...] : []
        while true {
            do {
                try await api.invites.attach(room: room, to: source)
                break
            } catch {
                let problem = AttachProblem(error)
                guard problem == .roomClosed, let pause = pauses.popFirst(), (try? await sleep(pause)) != nil else { throw problem }
            }
        }
        await changed(source, .room(room))
    }

    /// The card stays as a plain game. Nobody can answer or join any more.
    func cancel(_ source: InviteSource) async throws(AttachProblem) {
        do {
            try await api.invites.attach(room: nil, to: source)
        } catch {
            let problem = AttachProblem(error)
            // It is over anyway, which is what was asked for.
            if problem != .outdated { throw problem }
        }
        changes[source] = .cancelled
        finishChange(source)
    }

    private func changed(_ source: InviteSource, _ change: Change) async {
        changes[source] = change
        finishChange(source)
        await running[source]?.value
        await refresh(source)
    }

    // MARK: "The room is open"

    /// Loads what this account answered on this device.
    func resume(account: String) {
        guard answered?.account != account else { return }
        answered = file.read(account: account)
    }

    /// Asks for every answered invitation. Never through the notifications: reading those
    /// marks them as seen.
    /// - Parameter isNews: the server said that something changed, so no answer is young enough.
    func checkAnswered(isNews: Bool = false) async {
        answered?.dropEnded()
        save()
        for item in answered?.items ?? [] where !Task.isCancelled {
            if isNews { await refresh(item.id) } else { await appeared(item.id) }
        }
    }

    func showed(_ item: Opened) { opened.removeAll { $0.id == item.id } }

    /// The end of a login. The app also ends the empty session it starts with, and what this
    /// account answered before the restart is still in the file then.
    func signedOut() {
        dropErrand()
        errandResult = nil
        opened = []
        if answered != nil { file.clear() }
        answered = nil
    }

    private func settle(_ source: InviteSource, _ invite: RoomInvite) {
        guard let room = invite.roomId, let item = answered?.take(source) else { return }
        save()
        if invite.interested { opened.append(Opened(invite: item, room: room)) }
    }

    private func forget(_ source: InviteSource) {
        if answered?.take(source) != nil { save() }
    }

    private func save() {
        if let answered { file.write(answered) }
    }
}

extension GameRef {
    func with(kind: GameShareKind, room: String?) -> GameRef {
        GameRef(id: id, kind: kind, version: version, room: room, shot: shot, title: title, image: image, creator: creator)
    }
}

private extension Duration {
    var seconds: TimeInterval { TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18 }
}
