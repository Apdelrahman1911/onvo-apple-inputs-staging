import SwiftUI

/// A shared game, an invitation or a room, wherever it appears: with its live state and the
/// one thing to do about it.
///
///     GameShareCard(ref: game, source: .message(post.id), size: .post, createdAt: post.createdAt, author: post.author)
///     GameShareCard(ref: game, source: nil, size: .post)                  // a reply or a quoted post
///     GameShareCard(ref: game, source: nil, size: .bubble)                // a chat
///     GameShareCard(ref: game, source: .story(id), size: .story, createdAt: story.createdAt, author: story.author) { … }
///     GameShareCard(ref: game, source: nil, size: .post, onRemove: { … }) // a composer
///
/// It asks for news only while it is on screen and the app is in front.
struct GameShareCard: View {
    enum Size { case bubble, post, story }

    /// The card as it was sent.
    private let original: GameRef
    private let source: InviteSource?
    private let size: Size
    private let place: GameCardState.Place
    private let createdAt: Date?
    private let author: Author?
    private let guest: InviteGuest?
    private let onRemove: (() -> Void)?
    private let onSheet: ((Bool) -> Void)?

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(InviteBoard.self) private var invites
    @Environment(RoomBoard.self) private var rooms
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.scenePhase) private var phase
    @State private var now = Date.now
    @State private var isManaging = false
    @State private var afterManaging: (() -> Void)?

    /// - Parameters:
    ///   - source: the post or story that holds the invitation. Nil in chats, replies and quotes.
    ///   - createdAt: when the post was made. Its invitation ends a day later.
    ///   - author: who invites, for the message that their room is open.
    ///   - guest: whom the own invitation of a chat went to. The card waits for them.
    ///   - onRemove: turns the card into the preview of a composer, with a button to take it off.
    ///   - onSheet: tells whether a sheet of the card lies over the screen, for a story that waits meanwhile.
    init(ref: GameRef, source: InviteSource?, size: Size, createdAt: Date? = nil, author: Author? = nil,
         guest: InviteGuest? = nil, onRemove: (() -> Void)? = nil, onSheet: ((Bool) -> Void)? = nil) {
        original = ref
        self.source = source
        self.size = size
        self.createdAt = createdAt
        self.author = author
        self.guest = guest
        self.onRemove = onRemove
        self.onSheet = onSheet
        place = if onRemove != nil { .draft } else {
            switch source {
            case .story: .story
            case .message: .post(createdAt: createdAt ?? .distantFuture)
            case nil: size == .bubble ? .message : .reply
            }
        }
    }

    /// The game of the card, or the one its room went on with.
    private var ref: GameRef {
        guard let room = roomID, let game = rooms.moves[room] else { return original }
        return GameRef(game, kind: original.kind, room: original.room)
    }

    private var roomID: String? {
        invites.current(original, source: source).room ?? source.flatMap { invites.invites[$0]?.value?.roomId }
    }

    var body: some View {
        let facts = facts
        content(facts)
            .task(id: Watch(ref: ref, source: source, isActive: isActive)) {
                if isActive { await watch() }
            }
            .onChange(of: isManaging) { _, isOpen in onSheet?(isOpen) }
            // The card can go while its sheet is open, and then nothing else would say so.
            .onDisappear { if isManaging { onSheet?(false) } }
            .sheet(isPresented: $isManaging, onDismiss: managed) {
                if let source {
                    ManageInviteSheet(ref: facts.ref, title: facts.gameTitle, source: source) { afterManaging = $0 }
                }
            }
    }

    /// A game in front hides everything below it.
    private var isActive: Bool { phase == .active && play.stage != .fullScreen }

    private var facts: InviteCardFacts {
        InviteCardFacts(ref, source: source, place: place, signedIn: app.isMember, invites: invites, rooms: rooms,
                        currentRoom: play.session?.room?.id, guest: guest, inside: inside, now: now)
    }

    /// The player knows everybody in its own room, private or not.
    private var inside: [String] {
        guard guest != nil, let session = play.session, let room = session.room?.id, room == ref.room else { return [] }
        return session.people.values.map(\.username)
    }

    @ViewBuilder
    private func content(_ facts: InviteCardFacts) -> some View {
        if size == .story {
            StoryInvitePanel(facts: facts, isMember: app.isMember, waits: waits, perform: perform,
                             openGame: openGame, openCreator: openCreator)
        } else if facts.isUnknown {
            UnreadGameCard(ref: facts.ref, isLoading: facts.state.action == .loading, isCompact: size == .bubble, retry: retry)
        } else {
            InviteCardBody(facts: facts, faces: faces(facts), isCompact: size == .bubble, waits: waits, perform: perform, open: { open(facts) })
                .overlay(alignment: .topTrailing) {
                    if let onRemove {
                        IconButton(.close, label: tr("replyModal.removeMedia"), surface: .onArt, size: 32, action: onRemove).padding(4)
                    }
                }
        }
    }

    /// The people of the room. Before there is one: who asks, the reader as soon as they are in, and how many more.
    private func faces(_ facts: InviteCardFacts) -> [RoomCluster.Face] {
        if let room = facts.room {
            let own = play.session?.room?.id == room.id ? play.session?.faces : nil
            // Who sent it stands there at once. The answer about everybody in the room takes a moment, and can come before
            // the seat of a room that was opened just now.
            let sender = author.flatMap { $0.isGuest ? nil : [face($0)] } ?? []
            let known = own ?? facts.people ?? []
            return RoomCluster.faces(known.isEmpty ? sender : known, occupied: room.occupied)
        }
        guard facts.state.label == .playInvite, let author else { return [] }
        var people: [RoomFace] = []
        if !author.isGuest {
            people.append(face(author))
        }
        if facts.interest.isMine, let me = app.status?.user {
            people.append(RoomFace(username: me.username ?? "", displayName: me.displayName, avatarUrl: me.avatarUrl))
        }
        return RoomCluster.faces(people, occupied: 1 + facts.interest.count)
    }

    private func face(_ person: Author) -> RoomFace {
        RoomFace(isHost: true, username: person.username, displayName: person.displayName, avatarUrl: person.avatarUrl)
    }

    /// The first answer of this login explains what happens next.
    private var waits: Bool { source != nil && invites.firstAnswer == source }

    // MARK: Keeping up

    private struct Watch: Equatable {
        let ref: GameRef
        let source: InviteSource?
        let isActive: Bool
    }

    private func watch() async {
        await invites.games.load(ref.id)
        // A plain game does not change under the reader.
        guard ref.kind != .game else { return }
        var isFirst = true
        repeat {
            now = .now
            let current = invites.current(ref, source: source)
            if let source = InviteCardFacts.asksForInvite(current, source: source, place: place, signedIn: app.isMember) {
                if isFirst { await invites.appeared(source) } else { await invites.follow(source) }
            }
            if let room = roomID {
                if let game = source.flatMap({ invites.invites[$0]?.value?.currentGame }) { await rooms.moved(room, to: game, from: ref.id) }
                await rooms.refresh(ref.id)
                if rooms.rooms[ref.id]?.value?.contains(where: { $0.id == room }) == false { await rooms.seek(room, of: ref) }
            }
            if !isFirst { await invites.games.load(ref.id) }
            isFirst = false
        } while (try? await Task.sleep(for: .seconds(8))) != nil
    }

    private func retry() {
        Task {
            await invites.games.load(ref.id, again: true)
            if let source, app.isMember, ref.kind != .game { await invites.refresh(source) }
            if ref.room != nil { await rooms.refresh(ref.id) }
        }
    }

    // MARK: Actions

    private var target: GameTarget { invites.games.game(ref.id).map { GameTarget($0) } ?? GameTarget(id: ref.id) }

    /// A tap anywhere on an invitation opens what it invites to, like its button does. Only a plain game, and an
    /// invitation with nothing left to open, lead to the page of the game.
    private func open(_ facts: InviteCardFacts) {
        switch facts.state.action {
        case .back: perform(.back)
        case .join(let room, _, _): preview(room)
        case .viewRoom, .locked, .full, .manage(_, true):
            if let room = facts.room?.id ?? ref.room { preview(room) } else { openGame() }
        case .manage: isManaging = true
        case .play where ref.kind != .game: perform(.play)
        default: if let room = facts.room { preview(room.id) } else { openGame() }
        }
    }

    private func openGame() {
        leaveLocalSheet()
        router.open(.game(target))
    }

    private func openCreator() {
        guard let creator = facts.creator else { return }
        leaveLocalSheet()
        router.open(.profile(username: creator))
    }

    /// The sheet of a single screen, such as the answer to a question, would hide whatever opens.
    /// Sheets of the app and stories make room by themselves.
    private func leaveLocalSheet() {
        if router.sheet == nil, router.story == nil { router.closeLocalSheets() }
    }

    private func perform(_ action: GameCardState.Action) {
        switch action {
        case .none, .loading, .locked, .full: break
        case .retry: retry()
        case .play:
            guard let game = invites.games.game(ref.id) else { return openGame() }
            start(game)
        case .view: openGame()
        case .signIn: router.asMember(ref.kind == .game ? .general : .join) {}
        case .join(let room, _, _): preview(room)
        case .viewRoom: if let room = ref.room { preview(room) }
        case .back:
            leaveLocalSheet()
            router.sheet = nil
            play.expand()
        case .interest(let on, _): Task { await answer(!on) }
        case .manage: isManaging = true
        }
    }

    private func start(_ game: Game) {
        guard app.isMember || game.allowsGuests else {
            return router.asMember(.general) { [play] in play.play(game) }
        }
        // The player lies in the app, so a sheet would hide the game. A story closes itself.
        leaveLocalSheet()
        router.sheet = nil
        play.play(game)
    }

    /// Never straight into a room: the preview says what it is, and asks for a code.
    private func preview(_ id: String) {
        let room = rooms.rooms[ref.id]?.value?.first { $0.id == id }
        leaveLocalSheet()
        router.present(.roomPreview(RoomTarget(id: id, game: target, room: room, people: rooms.faces[id])))
    }

    private func answer(_ on: Bool) async {
        guard let source else { return }
        Haptics.play(on ? .success : .select)
        let host = author.map { AnsweredInvite.Host(name: $0.name, avatar: $0.avatarUrl) }
        let note = AnsweredInvite(source, game: ref.id, title: facts.gameTitle, host: host, postedAt: createdAt)
        if await invites.setInterested(on, source, note: note) != .accepted { toasts.error(tr("invite.reply.failed")) }
    }

    private func managed() {
        afterManaging?()
        afterManaging = nil
    }
}

#if DEBUG
#Preview("Game cards") {
    if let game = RoomSamples.game {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                GameShareCard(ref: GameRef(game), source: nil, size: .post)
                GameShareCard(ref: GameRef(game, kind: .invite), source: .message("1"), size: .post)
                GameShareCard(ref: GameRef(game, kind: .room, room: "r1"), source: nil, size: .bubble)
                GameShareCard(ref: GameRef(game, kind: .invite), source: nil, size: .post, onRemove: {})
                GameShareCard(ref: GameRef(game, kind: .invite), source: .story("1"), size: .story)
            }
            .padding(OnvoSpacing.page)
        }
        .roomPreviewSetting()
    }
}
#endif
