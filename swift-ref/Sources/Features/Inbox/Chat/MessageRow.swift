import SwiftUI

/// One message with everything around it: the day above, the face beside, the state below. Direct chats, groups and the
/// chat of a room all use it, so a message looks and answers the same everywhere.
struct MessageRow<Face: View, More: View>: View {
    let line: ChatLine
    let scene: ChatScene
    let author: Author?
    let isHighlighted: Bool
    let perform: (MessageAction) -> Void
    let onQuote: (ChatQuote) -> Void
    /// The name above, where there is no account behind it, such as a guest in a room.
    let guestName: String?
    let onPerson: ((Author) -> Void)?
    @ViewBuilder let picture: () -> Face
    /// After the common items of the menu.
    @ViewBuilder let more: () -> More
    @Environment(InviteBoard.self) private var invites
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.chatLook) private var look

    private var message: ChatMessage { line.message }

    var body: some View {
        VStack(spacing: 0) {
            if let heading = line.heading { DayHeading(heading: heading) }
            Group {
                if message.removed { removed } else { sent }
            }
            .padding(.top, line.startsRun ? ChatLayout.gap : ChatLayout.run)
        }
        .padding(.horizontal, OnvoSpacing.page)
        .background {
            if isHighlighted { OnvoColor.accentSoft.transition(.opacity) }
        }
        .onvoAnimation(OnvoMotion.layout, value: isHighlighted)
    }

    private var removed: some View {
        Text(tr("inbox.row.deleted"))
            .onvoFont(.meta)
            .italic()
            .foregroundStyle(look.quiet)
            .onChatPicture()
            .padding(.vertical, OnvoSpacing.xs)
            .padding(.leading, line.isMine ? 0 : ChatLayout.face + OnvoSpacing.sm)
            .frame(maxWidth: .infinity, alignment: line.isMine ? .trailing : .leading)
    }

    private var sent: some View {
        let content = ChatContent(message)
        let canReact = MessageAction.canReact(to: line, isOpen: scene.isOpen)
        let actions = MessageAction.menu(for: line, isOpen: scene.isOpen, isGroup: scene.isGroup, isKept: scene.isKept, canPlay: canPlay)
        let words = MessageWords(line: line, content: content, author: author, scene: scene)
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            if !line.isMine { face }
            VStack(alignment: line.isMine ? .trailing : .leading, spacing: ChatLayout.run) {
                if scene.isGroup, !line.isMine, line.startsRun { name }
                VStack(alignment: line.isMine ? .trailing : .leading, spacing: ChatLayout.run) {
                    bubble(content)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(words.spoken)
                        .accessibilityActions {
                            spokenActions(actions, canReact: canReact)
                            if !line.isMine { more() }
                        }
                    if let card = content.card { GameShareCard(ref: card, source: nil, size: .bubble, author: author, guest: guest) }
                    // The card plays alone. This is how somebody answers the invitation.
                    if actions.contains(.createRoom) {
                        OnvoButton(tr("invite.chat.createRoom"), icon: .door, kind: .secondary, size: .small) { perform(.createRoom) }
                    }
                }
                .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.bubble))
                .contextMenu {
                    MessageMenu(actions: actions, canReact: canReact, message: message, author: author, perform: perform)
                    if !line.isMine { more() }
                }
                if !message.reactions.isEmpty {
                    MessageReactions(reactions: message.reactions, isEnabled: canReact) { perform(.react($0)) }
                }
                if line.showsTime || line.delivery != nil {
                    MessageFooter(line: line, isGroup: scene.isGroup, onFailure: failed)
                        .padding(.horizontal, OnvoSpacing.xs)
                        // The message says it already. Only a failure is something to tap.
                        .accessibilityHidden(!isFailed)
                }
            }
            .frame(maxWidth: ChatLayout.bubble, alignment: line.isMine ? .trailing : .leading)
        }
        .padding(line.isMine ? .leading : .trailing, free)
        .frame(maxWidth: .infinity, alignment: line.isMine ? .trailing : .leading)
        .swipeToReply(isEnabled: actions.contains(.reply)) { perform(.reply) }
    }

    /// A message that is only a card still needs something that VoiceOver can stop at.
    @ViewBuilder
    private func bubble(_ content: ChatContent) -> some View {
        if content.text == nil, content.card != nil, message.reply == nil, !message.isStoryReply {
            Color.clear.frame(width: 1, height: 1)
        } else {
            MessageBubble(line: line, scene: scene, content: content, quoteName: quoteName, onQuote: onQuote)
        }
    }

    /// Large text needs the whole width.
    private var free: CGFloat {
        if textSize.isAccessibilitySize { return OnvoSpacing.sm }
        return line.isMine ? ChatLayout.free + ChatLayout.face + OnvoSpacing.sm : ChatLayout.free
    }

    @ViewBuilder
    private var face: some View {
        if line.startsRun, author != nil || guestName != nil {
            Button(action: openPerson) { picture() }
            .buttonStyle(.pressable)
            .disabled(author == nil)
            // The name in a group and the title of a direct chat lead to the same page.
            .accessibilityHidden(true)
        } else {
            Color.clear.frame(width: ChatLayout.face, height: 1)
        }
    }

    @ViewBuilder
    private var name: some View {
        if let author {
            Button(action: openPerson) {
                MemberName(author.name, badges: author.badgeMarks, style: .caption, weight: .semibold)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(1)
                    .onChatPicture()
                    .touchHeight(from: 18)
            }
            .buttonStyle(.pressable)
            .padding(.horizontal, OnvoSpacing.xs)
        } else {
            Text(verbatim: guestName ?? tr("inbox.someone"))
                .onvoFont(.caption, weight: .semibold)
                .foregroundStyle(OnvoColor.textSecondary)
                .onChatPicture()
                .padding(.horizontal, OnvoSpacing.xs)
        }
    }

    private func openPerson() {
        guard let author else { return }
        if let onPerson { onPerson(author) } else { router.open(.profile(author)) }
    }

    private var quoteName: String {
        guard let quote = message.reply else { return "" }
        return quote.senderId == scene.viewer ? tr("inbox.message.you") : quote.author ?? tr("inbox.message.member")
    }

    /// An own invitation waits for the other person, as soon as it is out.
    private var guest: InviteGuest? {
        guard line.isMine, let other = scene.other, line.delivery == nil || line.delivery == .sent || line.delivery == .read else { return nil }
        return InviteGuest(name: other.name, username: other.username, sentAt: message.createdAt,
                           hasAnswered: scene.answeredAt.map { $0 > message.createdAt } ?? false)
    }

    /// Only the release somebody was invited to can still be played together.
    private var canPlay: Bool {
        guard let ref = message.game, ref.kind == .invite, let version = ref.version else { return false }
        return invites.games.game(ref.id)?.version == version
    }

    private var isFailed: Bool {
        if case .failed = line.delivery { return true }
        return false
    }

    /// Sending the same again helps when something was wrong on the way, and not when it was
    /// the message.
    private func failed(_ failure: OutboxMessage.Failure) {
        switch failure {
        case .rejected, .roomClosed: perform(.edit)
        case .notAllowed, .replyGone, .other: perform(.retry)
        }
    }

    @ViewBuilder
    private func spokenActions(_ actions: [MessageAction], canReact: Bool) -> some View {
        if let quote = message.reply { Button(tr("inbox.message.showOriginal")) { onQuote(quote) } }
        // The message is one element, so its links have to be here to be found.
        if let address = message.body.flatMap({ ChatText.address($0) }) {
            Button(tr("media.openLink", ["site": address.host() ?? ""])) { openURL(address) }
        }
        ForEach(message.mentions.filter { scene.present.contains($0.id) }) { person in
            Button(tr("shell.viewProfile") + " " + OnvoFormat.leftToRight("@\(person.username)")) { router.open(.profile(username: person.username)) }
        }
        ForEach(actions, id: \.self) { action in
            Button(action.title(for: message, author: author)) { perform(action) }
        }
        if canReact {
            ForEach(ChatEmoji.allCases, id: \.self) { emoji in
                let isMine = message.myReaction == emoji.rawValue
                Button(tr(isMine ? "inbox.message.unreact" : "inbox.message.react") + " " + emoji.rawValue) { perform(.react(emoji.rawValue)) }
            }
        }
    }
}

extension MessageRow where Face == Avatar, More == EmptyView {
    /// In the messages, where everybody has an account.
    init(line: ChatLine, scene: ChatScene, author: Author?, isHighlighted: Bool, perform: @escaping (MessageAction) -> Void,
         onQuote: @escaping (ChatQuote) -> Void) {
        self.init(line: line, scene: scene, author: author, isHighlighted: isHighlighted, perform: perform, onQuote: onQuote,
                  guestName: nil, onPerson: nil,
                  picture: { Avatar(url: author?.avatarUrl, name: author?.name ?? "", size: ChatLayout.face) }, more: { EmptyView() })
    }
}

/// "Today", "Sun, Dec 20".
struct DayHeading: View {
    let heading: ChatTimeline.Heading
    @Environment(\.chatLook) private var look

    var body: some View {
        Text(verbatim: text)
            .onvoFont(.caption, weight: .semibold)
            .foregroundStyle(look.quiet)
            .onChatPicture()
            .frame(maxWidth: .infinity)
            .padding(.top, OnvoSpacing.xl)
            .accessibilityAddTraits(.isHeader)
    }

    private var text: String {
        switch heading {
        case .today: return tr("inbox.chat.today")
        case .yesterday: return tr("inbox.chat.yesterday")
        case .weekday(let date): return OnvoFormat.weekday(date)
        case .date(let date): return OnvoFormat.date(date)
        }
    }
}

/// A message as VoiceOver reads it.
@MainActor
struct MessageWords {
    let spoken: String

    init(line: ChatLine, content: ChatContent, author: Author?, scene: ChatScene) {
        let message = line.message
        var parts = [line.isMine ? tr("inbox.message.you") : author?.name ?? tr("inbox.someone")]
        if message.isStoryReply { parts.append(tr("inbox.message.story")) }
        if let text = content.text { parts.append(text) }
        if let card = content.card { parts.append([card.kind.label, card.title].compactMap { $0 }.joined(separator: " ")) }
        if content.text == nil, content.card == nil { parts.append(tr("dm.attachment")) }
        parts.append(OnvoFormat.time(message.createdAt))
        if message.editedAt != nil { parts.append(tr("inbox.message.edited")) }
        switch line.delivery {
        case .sending: parts.append(tr("inbox.message.sending"))
        case .waiting: parts.append(tr("inbox.message.waiting"))
        case .failed(let failure): parts.append(failure.text(isGroup: scene.isGroup))
        case .sent: parts.append(tr("inbox.message.sent"))
        case .read: parts.append(tr("inbox.message.read"))
        case nil: break
        }
        parts += message.reactions.map { "\($0.emoji) \($0.count)" }
        spoken = parts.joined(separator: ", ")
    }
}
