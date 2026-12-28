import SwiftUI

/// One open conversation.
struct ChatView: View {
    let chat: ChatModel
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(ChatOutbox.self) private var outbox
    @Environment(Relationships.self) private var relationships
    @Environment(PlayCenter.self) private var play
    @Environment(InviteBoard.self) private var invites
    @Environment(\.scenePhase) private var scenePhase
    @State private var composer: ComposerState?
    @State private var isAtEnd = true
    @State private var floor: CGFloat = .infinity
    @State private var isOnTop = false
    @Environment(\.isInPageSheet) private var isInSheet
    @State private var isPicking = false
    /// What was chosen there. It goes on once the picker is gone, because the form of a new room is a sheet too.
    @State private var picked: (game: Game, way: GameSending)?
    @State private var isAdding = false
    @State private var question: ChatQuestion?
    @State private var isDressing = false
    /// What somebody tries on at the moment.
    @State private var fitting: ChatFitting?
    @FocusState private var isFocused: Bool

    private var saved: ChatFitting { ChatFitting(theme: chat.theme, photo: ChatWallpapers.shared.picture(behind: chat.chat, of: model.status?.user.id)) }

    var body: some View {
        let worn = fitting ?? saved, look = ChatLook(worn.theme)
        content
            .safeAreaInset(edge: .top, spacing: 0) { OfflineBanner() }
            .chatBar { bar }
            .background { ChatGround(look: look, photo: worn.photo).ignoresSafeArea().onvoAnimation(OnvoMotion.fade, value: worn) }
            .environment(\.chatLook, look)
            .environment(\.isOnChatPicture, worn.photo != nil)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { ChatFace(chat: chat) }
                ToolbarItem(placement: .topBarTrailing) {
                    if chat.phase != .gone {
                        ChatMenu(chat: chat, onTheme: { isDressing = true }, onBlock: { question = .block }, onAdd: { isAdding = true }, onLeave: { question = .leave })
                            .tint(OnvoColor.text)
                    }
                }
            }
            .barTitle(chat.name, subtitle: chat.barDetail)
            .environment(\.openURL, OpenURLAction(handler: open))
            .modifier(ChatQuestions(question: $question, chat: chat, composer: composer))
            .sheet(isPresented: $isPicking, onDismiss: sendGame) {
                GamePicker(for: chat.name) { picked = ($0, $1) } onRoom: { composer?.attach($0) }
            }
            .sheet(isPresented: $isAdding) {
                if let group = chat.group { GroupEditorSheet(mode: .add(to: group) { Task { await chat.refresh() } }) }
            }
            .sheet(isPresented: $isDressing, onDismiss: { fitting = nil }) { ChatThemeSheet(chat: chat, saved: saved, fitting: $fitting) }
            .task(id: model.status?.user.id) { await ChatWallpapers.shared.load(chat.chat, of: model.status?.user.id) }
            #if DEBUG
            .task { if DemoMode.showsThemes { try? await Task.sleep(for: .seconds(1)); isDressing = true } }
            #endif
            .modifier(following)
    }

    // MARK: Parts

    @ViewBuilder
    private var content: some View {
        switch chat.phase {
        case .loading: ChatSkeleton()
        case .failed: ErrorState(message: tr("inbox.chat.loadFailed")) { Task { await chat.refresh() } }
        case .gone:
            EmptyState(icon: .lock, title: tr("inbox.group.gone")) {
                OnvoButton(tr("inbox.question.back"), kind: .secondary) { router.leave(chat.chat) }
            }
        case .ready where chat.isEmpty && !chat.hasOlder:
            ScrollView { ChatIntro(chat: chat).padding(.top, OnvoSpacing.xxl) }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
        case .ready:
            ChatMessages(chat: chat, floor: floor, isWriting: isFocused, isAtEnd: $isAtEnd, perform: perform)
        }
    }

    @ViewBuilder
    private var bar: some View {
        if chat.phase != .gone, chat.phase != .failed {
            Group {
                if let lock = chat.lock {
                    ChatLockBar(lock: lock, person: chat.person) { isAdding = true }
                } else if let composer {
                    MessageComposer(composer: composer, chat: chat, isFocused: $isFocused, onAttach: { isPicking = true }, onSend: send)
                }
            }
            .frame(maxWidth: ChatLayout.column)
            .padding(.horizontal, OnvoSpacing.md)
            .padding(.vertical, OnvoSpacing.sm)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { floor = $0 }
        }
    }

    // MARK: Keeping up

    private var following: ChatFollowing {
        ChatFollowing(
            chat: chat,
            isBlocked: chat.person.map { relationships.isBlocked($0.id, loaded: chat.isBlocked) } ?? false,
            isReading: isReading,
            appeared: {
                isOnTop = true
                ChatPresence.entered(chat.chat)
                if composer == nil {
                    let state = ComposerState(chat: chat.chat, api: model.api, outbox: outbox)
                    composer = state
                    Task { await state.restore() }
                }
            },
            left: {
                isOnTop = false
                ChatPresence.left(chat.chat)
                // After leaving a group or blocking somebody there is nothing to keep.
                if chat.phase != .gone, chat.lock != .blocked { composer?.flush() }
            },
            changed: {
                for id in [composer?.editing?.message.id, composer?.reply?.id].compactMap({ $0 }) where chat.line(of: id)?.message.removed == true {
                    composer?.removed(id)
                }
            },
            saved: { composer?.flush() })
    }

    /// The other person sees that a message was read, so it has to be on the screen for sure.
    private var isReading: Bool {
        NetworkStatus.shared.isOnline && isOnTop && isAtEnd && scenePhase == .active && chat.phase == .ready && router.story == nil
            && (isInSheet || (router.sheet == nil && router.inner == nil && play.stage != .fullScreen)) && !isPicking && !isAdding
    }

    // MARK: Actions

    private func send() {
        guard let composer else { return }
        if composer.isEditing {
            // Without a change there is nothing to do.
            if let (line, text) = composer.takeEdit() { save(text, in: line) } else if composer.hasText { composer.cancelEdit() }
            return
        }
        guard let draft = composer.take() else { return }
        Haptics.play(draft.game == nil ? .tap : .success)
        chat.send(draft)
    }

    /// The words come back when they were refused, unless another edit has begun.
    private func save(_ text: String, in line: ChatLine) {
        Task {
            guard await !chat.change(line, .edit(text)), let composer, !composer.isEditing,
                  chat.isOpen, chat.line(of: line.message.id)?.message.removed == false else { return }
            composer.edit(line, with: text)
        }
    }

    private func sendGame() {
        guard let picked else { return }
        self.picked = nil
        switch picked.way {
        case .game: composer?.attach(GameRef(picked.game, kind: .game))
        case .newRoom: openRoom(of: GameTarget(picked.game))
        case .ownRoom(let room): invites.invite(chat.chat, name: chat.name, to: room, of: picked.game)
        }
    }

    /// The board waits for the room and sends it here, also when this page is long closed.
    private func openRoom(of game: GameTarget) {
        invites.begin(RoomErrand(purpose: .chat(chat.chat, name: chat.name), game: game.id, knownRoom: play.session?.room?.id))
        router.present(.createRoom(game))
    }

    /// Somebody answers an invitation that has no room yet. In a room of the game already, that one is meant.
    private func openRoom(for invitation: GameRef) {
        let game = invites.games.game(invitation.id)
        if let game, let room = play.ownRoom(of: game.id) { return invites.invite(chat.chat, name: chat.name, to: room, of: game) }
        openRoom(of: game.map { GameTarget($0) } ?? GameTarget(id: invitation.id))
    }

    private func perform(_ action: MessageAction, _ line: ChatLine) {
        let message = line.message
        switch action {
        case .react(let emoji):
            Haptics.play(.select)
            Task { await chat.change(line, .react(emoji)) }
        case .reply: composer?.answer(ChatQuote(message, author: chat.author(of: message)))
        case .createRoom: if let game = message.game { openRoom(for: game) }
        case .copy:
            UIPasteboard.general.string = message.body
            toasts.success(tr("inbox.message.copied"))
        case .edit:
            guard !line.isSettled, let id = line.entry, let entry = outbox.entries.first(where: { $0.id == id }) else {
                composer?.edit(line)
                return
            }
            outbox.discard(id)
            composer?.takeBack(entry.message)
        case .report: router.present(.report(ReportTarget(kind: .user, id: message.senderId)))
        case .unsend: question = .unsend(line)
        case .retry: if let id = line.entry { outbox.retry(id) }
        case .discard: if let id = line.entry { outbox.discard(id) }
        }
    }

    /// Links in a chat open on top of it, so the way back leads to the conversation.
    private func open(_ url: URL) -> OpenURLAction.Result {
        if url.scheme == MessageText.scheme {
            let id = url.absoluteString.dropFirst(MessageText.scheme.count + 1)
            let person = (chat.others + (chat.group?.members ?? [])).first { $0.id == id }
            if let person { router.open(.profile(person)) }
            return .handled
        }
        guard let link = AppLink(url, site: OnvoConfig.webBaseURL) else { return .systemAction }
        router.follow(link)
        return .handled
    }
}

private extension View {
    /// The composer floats: messages scroll under it and fade.
    @ViewBuilder
    func chatBar(@ViewBuilder _ bar: () -> some View) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0, content: bar)
        }
        #else
        safeAreaInset(edge: .bottom, spacing: 0, content: bar)
        #endif
    }
}

extension AppRouter {
    /// Takes a chat, and the page about it, off the stack.
    func leave(_ chat: ChatID) {
        guard case .group(let id) = chat else { return }
        stack.path.removeAll { $0 == .group(id: id) || $0 == .groupInfo(id: id) }
    }
}
