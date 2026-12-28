import SwiftUI

/// People and groups to send something to. Typing looks for others.
///
///     RecipientStrip(title: …, link: url)                      // a post, a story or a profile goes out with one tap
///     RecipientStrip(title: …, game: game, letter: letter, plain: plain, inside: names)   // an invitation opens as a message, and then waits for them
///
/// It brings the search field with it and has the margins of a page.
struct RecipientStrip: View {
    private let title: String
    private let link: URL?
    private let letter: InviteLetter?
    /// The game without an invitation. With it, somebody who is chosen for an invitation without a room leads to the question.
    private let plain: InviteLetter?
    private let game: Game?
    /// The usernames of those who are in the room already.
    private let inside: [String]
    private let onFailure: (OutboxMessage.Failure) -> Void

    @Environment(AppModel.self) private var app
    @Environment(Relationships.self) private var people
    @Environment(InviteBoard.self) private var invites
    @Environment(PlayCenter.self) private var play
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model = RecipientsModel()
    @State private var query = ""
    @State private var problem: Delivery.Refusal?
    @State private var writing: Recipient?
    @State private var isPlain = false
    @State private var asking: Recipient?
    /// Gets the message once the question is gone.
    @State private var chosen: Recipient?
    private var leave = ShareExit()

    init(title: String, link: URL) {
        self.title = title
        (self.link, letter, plain, game, inside) = (link, nil, nil, nil, [])
        onFailure = { _ in }
    }

    /// - Parameter onFailure: for a sheet that wants to look again at what it shares.
    init(title: String, game: Game, letter: InviteLetter, plain: InviteLetter, inside: [String],
         onFailure: @escaping (OutboxMessage.Failure) -> Void) {
        self.title = title
        (link, self.letter, self.plain, self.game, self.inside) = (nil, letter, plain, game, inside)
        self.onFailure = onFailure
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(title).padding(.horizontal, OnvoSpacing.page)
            SearchField(text: $query, prompt: tr("invite.find"), isLoading: model.isSearching)
                .padding(.horizontal, OnvoSpacing.page)
            if let found = model.found { results(found) } else { suggestions }
            if let problem {
                Hint(problem.text(to: nil), icon: .alert, tone: .danger)
                    .padding(.horizontal, OnvoSpacing.page)
                    .transition(.opacity)
            }
        }
        .onvoAnimation(OnvoMotion.control, value: problem)
        .task { await model.load(app.api, me: app.status?.user.id) }
        .onChange(of: query) { _, text in model.search(text) }
        .sheet(item: $writing) { recipient in
            if let letter = isPlain ? plain : letter {
                InviteMessageSheet(recipient: recipient, letter: letter) { await send($0, to: recipient) }
            }
        }
        .sheet(item: $asking, onDismiss: { if isPlain { (writing, chosen) = (chosen, nil) } }) { recipient in
            if let game { SendGameSheet(game: game, name: recipient.name) { answer($0, game, recipient) } }
        }
    }

    /// Blocking somebody must take effect here at once.
    private func visible(_ list: [Recipient]) -> [Recipient] {
        let blocked = people.blocked
        return list.filter { if case .direct(let id) = $0.id { !blocked.contains(id) } else { true } }
    }

    // MARK: Suggestions

    @ViewBuilder
    private var suggestions: some View {
        switch model.suggested {
        case .idle, .loading:
            HStack(spacing: OnvoSpacing.md) {
                ForEach(0..<5, id: \.self) { _ in
                    VStack(spacing: OnvoSpacing.sm) {
                        SkeletonCircle(size: 60)
                        SkeletonLine(width: 44, height: 10)
                    }
                    .frame(width: 72)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .skeleton()
        case .failed(let error):
            InlineErrorState(error: error) { Task { await model.load(app.api, me: app.status?.user.id) } }
        case .loaded(let list):
            let list = visible(list)
            if typeSize.isAccessibilitySize {
                // A name under a face would not fit at these sizes.
                rows(Array(list.prefix(8)))
            } else if !list.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: OnvoSpacing.xs) {
                        ForEach(list) { recipient in
                            RecipientFace(recipient: recipient, standing: standing(recipient)) { tapped(recipient) }
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.page - 6)
                }
                .frame(height: 100)
            }
        }
    }

    // MARK: Search

    @ViewBuilder
    private func results(_ found: LoadState<[Recipient]>) -> some View {
        switch found {
        case .idle, .loading:
            SkeletonList(3) { SkeletonRow() }
        case .failed(let error):
            InlineErrorState(error: error) { model.search(query) }
        case .loaded(let list):
            let list = visible(list)
            if !list.isEmpty {
                rows(list)
            } else if !model.isSearching {
                Hint(tr("invite.nobody")).padding(.horizontal, OnvoSpacing.page)
            }
        }
    }

    private func rows(_ list: [Recipient]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(list) { recipient in
                RecipientRow(recipient: recipient, standing: standing(recipient)) { tapped(recipient) }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }

    // MARK: Sending

    private func standing(_ recipient: Recipient) -> RecipientStanding? {
        let isInside = if case .person(let person) = recipient.kind { InviteWait.has(person.username, in: inside) } else { false }
        let asked = letter?.card.room.flatMap { invites.asked[$0] } ?? []
        return RecipientStanding(model.progress[recipient.id], isInvitation: letter.map { $0.card.kind != .game } ?? false,
                                 wasAsked: asked.contains(recipient.id), isInside: isInside)
    }

    /// The failure belongs to the message sheet. Whoever shares only has to know about it.
    private func send(_ parcel: RecipientsModel.Parcel, to recipient: Recipient) async -> Delivery.Refusal? {
        let failure = await model.send(parcel, to: recipient)
        if let failure { onFailure(failure.reason) } else if let room = letter?.card.room { invites.didAsk(recipient.id, to: room) }
        return failure
    }

    private func tapped(_ recipient: Recipient) {
        guard standing(recipient)?.isDone != true else { return openChat(recipient) }
        problem = nil
        guard let link else {
            isPlain = false
            if letter?.plan.kind == .invite { asking = recipient } else { writing = recipient }
            return
        }
        Task {
            // Only a message that is nothing but the address becomes a card in the chat.
            if let failure = await model.send(RecipientsModel.Parcel(text: link.absoluteString), to: recipient) {
                Haptics.play(.failure)
                problem = failure
            } else if model.progress[recipient.id] == .sent {
                Haptics.play(.success)
                AccessibilityNotification.Announcement(tr("invite.sentTo", ["name": recipient.name])).post()
            }
        }
    }

    private func answer(_ way: GameSending, _ game: Game, _ recipient: Recipient) {
        switch way {
        case .game: (chosen, isPlain) = (recipient, true)
        case .ownRoom(let room): invites.invite(recipient.id, name: recipient.name, to: room, of: game)
        case .newRoom:
            let errand = RoomErrand(purpose: .chat(recipient.id, name: recipient.name), game: game.id, knownRoom: play.session?.room?.id)
            leave { [invites] router in
                invites.begin(errand)
                router.present(.createRoom(GameTarget(game)))
            }
        }
    }

    private func openChat(_ recipient: Recipient) {
        leave { router in
            switch (recipient.id, recipient.kind) {
            case (_, .person(let person)): router.open(.direct(ChatPeer(handle: person.username, author: person)))
            case (.group(let id), _): router.open(.group(id: id))
            default: break
            }
        }
    }
}
