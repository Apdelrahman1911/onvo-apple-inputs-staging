import SwiftUI

/// What a row needs to know about its chat.
struct ChatScene: Equatable {
    var viewer: String?
    var isGroup = false
    /// Replies and reactions are possible.
    var isOpen = false
    /// The server keeps the messages. Those of a room are gone with it, so nobody can edit or unsend them.
    var isKept = true
    /// Whose names are links.
    var present: Set<String> = []
    /// The other person of a direct chat, and when they wrote last.
    var other: Author?
    var answeredAt: Date?
}

/// The words of a message on their colored ground.
struct MessageBubble: View {
    let line: ChatLine
    let scene: ChatScene
    let content: ChatContent
    let quoteName: String
    let onQuote: (ChatQuote) -> Void
    @Environment(\.chatLook) private var look

    private var message: ChatMessage { line.message }
    private var quiet: Color { line.isMine ? look.onMineSecondary : OnvoColor.textSecondary }

    /// Nothing but emoji needs no ground.
    private var isBare: Bool {
        message.reply == nil && message.tag == nil && !message.isStoryReply && content.text.map(ChatText.isOnlyEmoji) == true
    }

    var body: some View {
        if isBare, let text = content.text {
            Text(verbatim: text).onvoFont(.number)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                if message.isStoryReply { story }
                if let tag = message.tag { about(tag) }
                if let quote = message.reply {
                    Button { onQuote(quote) } label: { QuoteLine(quote: quote, name: quoteName, isMine: line.isMine) }
                        .buttonStyle(.pressable)
                }
                if let text = content.text {
                    MessageText(text: text, message: message, isMine: line.isMine, present: scene.present, viewer: scene.viewer)
                } else if content.card == nil {
                    // Something this app does not open. Its address must not be loaded.
                    HStack(spacing: 6) {
                        Icon(.attach, size: 17)
                        Text(tr("dm.attachment")).onvoFont(.callout)
                    }
                    .foregroundStyle(quiet)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background { if line.isMine { OwnBubbleColor(colors: look.mine).clipShape(shape) } else { shape.fill(ground) } }
            .overlay { if namesViewer, !look.isStandard { shape.strokeBorder(look.accent, lineWidth: 1.5) } }
        }
    }

    private var story: some View {
        let label = message.storyLabel.map { $0 == "photo" ? tr("inbox.message.photo") : $0 }
        return Text(verbatim: [tr("inbox.message.story"), label].compactMap { $0 }.joined(separator: " · "))
            .onvoFont(.caption)
            .lineLimit(2)
            .foregroundStyle(quiet)
    }

    /// "Mosslight feedback", above what a player wrote about it.
    private func about(_ tag: MessageTag) -> some View {
        HStack(spacing: 5) {
            Icon(.games, size: 14, relativeTo: .caption)
            Text(tr("inbox.tag.feedback", ["game": tag.title])).onvoFont(.caption, weight: .semibold).lineLimit(2)
        }
        .foregroundStyle(quiet)
    }

    private var namesViewer: Bool { !line.isMine && message.mentions.contains { $0.id == scene.viewer } }
    private var ground: Color { namesViewer && look.isStandard ? OnvoColor.accentSoft : look.theirs }

    /// The side of the writer gets a tight corner where two bubbles of a run touch.
    private var shape: UnevenRoundedRectangle {
        let round = OnvoRadius.bubble
        let top = line.startsRun ? round : OnvoRadius.bubbleTail
        let bottom = line.endsRun ? round : OnvoRadius.bubbleTail
        return line.isMine
            ? UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: round, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: round, topTrailingRadius: round, style: .continuous)
    }
}

/// Edited, the time, and what became of an own message.
struct MessageFooter: View {
    let line: ChatLine
    let isGroup: Bool
    let onFailure: (OutboxMessage.Failure) -> Void
    @Environment(\.chatLook) private var look

    var body: some View {
        if case .failed(let failure) = line.delivery {
            Button { onFailure(failure) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Icon(.alert, size: 14).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    Text(failure.text(isGroup: isGroup))
                        .onvoFont(.caption)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(OnvoColor.danger)
                .touchHeight(from: 24)
            }
            .buttonStyle(.pressable)
        } else {
            HStack(spacing: 5) {
                if line.message.editedAt != nil { Text(tr("inbox.message.edited")) }
                if line.showsTime { Text(verbatim: OnvoFormat.time(line.message.createdAt)) }
                if line.delivery == .waiting { Text(tr("inbox.message.waiting")) }
                if let mark { Icon(mark, size: 14).contentTransition(.opacity) }
            }
            .onvoFont(.caption)
            .foregroundStyle(line.delivery == .read ? OnvoColor.textSecondary : look.quiet)
            .onChatPicture()
            .onvoAnimation(OnvoMotion.control, value: line.delivery)
        }
    }

    private var mark: OnvoIcon? {
        switch line.delivery {
        case .sending, .waiting: .clock
        case .sent: .check
        case .read: .checkDouble
        case .failed, nil: nil
        }
    }
}

extension OutboxMessage.Failure {
    @MainActor
    func text(isGroup: Bool) -> String {
        switch self {
        case .notAllowed: tr(isGroup ? "inbox.chat.noRecipients" : "inbox.message.notSent")
        case .rejected: tr("inbox.chat.rejected")
        case .replyGone: tr("inbox.chat.replyGone")
        case .roomClosed: tr("rooms.state.gone")
        case .other: tr("inbox.message.failed")
        }
    }
}

/// Emoji that people put on a message.
struct MessageReactions: View {
    let reactions: [ChatReaction]
    let isEnabled: Bool
    let onTap: (String) -> Void
    @Environment(\.chatLook) private var look

    var body: some View {
        FlowLayout(spacing: OnvoSpacing.xs) {
            ForEach(reactions, id: \.emoji) { reaction in
                Button { onTap(reaction.emoji) } label: {
                    HStack(spacing: 4) {
                        Text(verbatim: reaction.emoji)
                        Text(verbatim: OnvoFormat.compact(reaction.count))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(reaction.count)))
                            .foregroundStyle(OnvoColor.text)
                    }
                    .onvoFont(.caption, weight: .semibold)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 28)
                    .background(look.isStandard ? reaction.mine ? OnvoColor.accentSoft : OnvoColor.fill : look.theirs, in: Capsule())
                    .overlay { if reaction.mine { Capsule().strokeBorder(look.isStandard ? OnvoColor.ring : look.accent, lineWidth: 1) } }
                    .touchHeight(from: 28)
                }
                .buttonStyle(.pressable)
                .disabled(!isEnabled)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .accessibilityHint(tr(reaction.mine ? "inbox.message.unreact" : "inbox.message.react"))
                .accessibilityAddTraits(reaction.mine ? .isSelected : [])
            }
        }
        .onvoAnimation(OnvoMotion.control, value: reactions)
    }
}
