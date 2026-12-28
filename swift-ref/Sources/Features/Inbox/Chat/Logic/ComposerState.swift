import Foundation
import Observation

/// What is being written in one chat. The outbox keeps it, so it is still there tomorrow.
@MainActor @Observable
final class ComposerState {
    let chat: ChatID
    private(set) var text = ""
    private(set) var reply: ChatQuote?
    private(set) var game: GameRef?
    private(set) var editing: ChatLine?
    /// Counts the moments when the keyboard should come up.
    private(set) var focusRequests = 0

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let outbox: ChatOutbox
    @ObservationIgnored private var aside: ChatDraft?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var lookup: Task<Void, Never>?
    /// Before the last draft was read, an empty field must not replace it.
    @ObservationIgnored private var isRestored = false

    /// From here on the field says how much is left.
    static let warning = 200

    init(chat: ChatID, api: OnvoAPI, outbox: ChatOutbox) {
        self.chat = chat
        self.api = api
        self.outbox = outbox
    }

    /// Takes up what was left unfinished.
    func restore() async {
        await outbox.ready()
        isRestored = true
        guard text.isEmpty, editing == nil, let draft = outbox.drafts[chat] else { return }
        // Somebody may have been quicker and chosen a message to answer, or a game.
        let chosen = (reply: reply, game: game)
        use(draft)
        reply = chosen.reply ?? reply
        game = chosen.game ?? game
    }

    private func use(_ draft: ChatDraft) {
        text = draft.text
        reply = draft.reply
        game = draft.game?.card
    }

    // MARK: Facts for the view

    var isEditing: Bool { editing != nil }
    var hasText: Bool { !text.allSatisfy(\.isWhitespace) }
    var canSend: Bool { hasText || (game != nil && !isEditing) }
    var left: Int? {
        let left = DirectMessageDraft.maxLength - text.apiLength
        return left <= Self.warning ? left : nil
    }

    /// People that the letters after "@" could mean.
    func suggestions(among people: [Author]) -> [Author] {
        guard let query = ChatText.mentionQuery(text) else { return [] }
        return people.filter { person in
            guard !person.username.isEmpty, person.username.lowercased() != query else { return false }
            return query.isEmpty || person.username.lowercased().contains(query) || person.name.lowercased().contains(query)
        }
    }

    // MARK: Writing

    func type(_ next: String) {
        guard next != text else { return }
        isRestored = true
        let isPaste = next.count - text.count > 8
        text = next
        let fitting = ChatText.clipped(next)
        if fitting != next {
            // A text field ignores another text while it reports its own, and would go on
            // showing words that are not sent.
            Task { [weak self] in
                guard let self, self.text == next else { return }
                self.text = fitting
                self.save()
            }
        }
        if isPaste { attachAddress() }
        save()
    }

    func startMention() {
        type(ChatText.startingMention(text))
        focusRequests += 1
    }

    func complete(with person: Author) { type(ChatText.completing(text, with: person.username)) }

    func attach(_ next: GameRef?) {
        lookup?.cancel()
        game = next
        save()
    }

    func answer(_ quote: ChatQuote) {
        if isEditing { cancelEdit() }
        reply = quote
        focusRequests += 1
        save()
    }

    func dropReply() {
        reply = nil
        save()
    }

    /// The draft waits until the edit is done.
    /// - Parameter words: an edit that did not get through, to go on with it.
    func edit(_ line: ChatLine, with words: String? = nil) {
        if !isEditing { aside = draft }
        lookup?.cancel()
        use(ChatDraft(text: words ?? line.message.body ?? ""))
        editing = line
        focusRequests += 1
    }

    func cancelEdit() {
        guard isEditing else { return }
        editing = nil
        use(aside ?? ChatDraft())
        aside = nil
    }

    /// Takes a message back that did not go out. What was in the field goes on below it.
    func takeBack(_ message: OutboxMessage) {
        if isEditing { cancelEdit() }
        let rest = text
        use(ChatDraft(text: message.body ?? "", reply: message.reply ?? reply, game: message.game ?? draft.game))
        if rest.contains(where: { !$0.isWhitespace }) { text = ChatText.clipped(text.isEmpty ? rest : text + "\n" + rest) }
        focusRequests += 1
        save()
    }

    /// A message was unsent. Nobody can edit or quote it any more.
    func removed(_ message: String) {
        if editing?.message.id == message { cancelEdit() }
        if reply?.id == message { dropReply() }
    }

    /// Empties the field and returns what was in it.
    func take() -> ChatDraft? {
        guard canSend, !isEditing else { return nil }
        lookup?.cancel()
        let taken = draft
        use(ChatDraft())
        flush()
        return taken
    }

    /// Ends the edit. Nil when nothing was changed.
    func takeEdit() -> (line: ChatLine, text: String)? {
        guard let line = editing, hasText else { return nil }
        let next = text.trimmed(to: DirectMessageDraft.maxLength)
        cancelEdit()
        return next == line.message.body ? nil : (line, next)
    }

    // MARK: Addresses

    /// A pasted address of a game or a listed room becomes a card. Everything the server would
    /// refuse as a card stays in the text: private rooms, and games that are shared by link.
    private func attachAddress() {
        guard !isEditing, let found = PastedGame.trailing(in: text), found.game.share != nil else { return }
        let written = text, ref = found.game.ref
        lookup?.cancel()
        lookup = Task { [weak self, api] in
            guard let card = try? await api.games.card(ref.id) else { return }
            if let room = ref.room {
                guard let open = try? await api.rooms.list(ref.id), open.contains(where: { $0.id == room }) else { return }
            }
            guard let self, !Task.isCancelled, self.text == written, !self.isEditing else { return }
            self.text = found.caption
            self.game = GameRef(card, kind: ref.kind, room: ref.room)
            self.save()
        }
    }

    // MARK: Keeping

    private var draft: ChatDraft {
        ChatDraft(text: text, reply: reply, game: game.flatMap { QueuedGame($0) })
    }

    private func save() {
        guard !isEditing else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            self?.flush()
        }
    }

    /// Writes now, because the screen or the app goes away.
    func flush() {
        saving?.cancel()
        let draft = aside ?? draft
        guard isRestored || !draft.isEmpty else { return }
        outbox.setDraft(draft, in: chat)
    }
}
