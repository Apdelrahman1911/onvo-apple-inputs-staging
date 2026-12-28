import SwiftUI

/// A chat, a group or a question in the inbox: who, when, what, and whether it is new.
struct InboxRow: View {
    let entry: InboxEntry
    /// In the list of shared games.
    var isShare = false
    @Environment(AppModel.self) private var model
    @Environment(ChatOutbox.self) private var outbox
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let words = InboxRowWords(entry, me: model.status?.user.id, isShare: isShare, isUnread: isUnread, unsent: unsent)
        HStack(spacing: OnvoSpacing.md) {
            InboxPicture(content: entry.content)
            VStack(alignment: .leading, spacing: 4) {
                if textSize.isAccessibilitySize {
                    title(words)
                    HStack(spacing: OnvoSpacing.sm) { time(words); marks(words) }
                    preview(words).lineLimit(3)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: OnvoSpacing.sm) {
                        title(words).frame(maxWidth: .infinity, alignment: .leading)
                        time(words)
                    }
                    HStack(spacing: OnvoSpacing.sm) {
                        preview(words).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        marks(words)
                    }
                }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var unsent: InboxRowWords.Unsent? {
        guard !isShare, let chat = entry.chat else { return nil }
        if outbox.hasFailure(in: chat) { return .failed }
        return outbox.drafts[chat].map { .draft($0.text.isEmpty ? tr("dm.attachment") : $0.text) }
    }

    private var isUnread: Bool { entry.isUnread(model.inbox) }

    private func title(_ words: InboxRowWords) -> some View {
        MemberName(words.title, badges: words.badges, style: .callout, weight: .semibold)
            .foregroundStyle(OnvoColor.text)
            .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
    }

    private func time(_ words: InboxRowWords) -> some View {
        Text(verbatim: words.time)
            .onvoFont(.meta)
            .monospacedDigit()
            .foregroundStyle(OnvoColor.textTertiary)
            .fixedSize()
    }

    private func preview(_ words: InboxRowWords) -> some View {
        Text(verbatim: words.preview)
            .onvoFont(.label, weight: isUnread ? .semibold : .regular)
            .foregroundStyle(words.isFailed ? OnvoColor.danger : isUnread ? OnvoColor.text : OnvoColor.textSecondary)
            .truncationMode(.tail)
    }

    @ViewBuilder
    private func marks(_ words: InboxRowWords) -> some View {
        if entry.isMuted {
            Icon(.bellOff, size: 15).foregroundStyle(OnvoColor.textTertiary)
        } else if isUnread {
            if entry.mentionsViewer {
                Icon(.mention, size: 13)
                    .foregroundStyle(OnvoColor.onAction)
                    .padding(4)
                    .background(OnvoColor.action, in: Circle())
                    .transition(.scale.combined(with: .opacity))
            } else {
                // Lemon alone disappears on white, so the mark takes the darker tone there.
                Circle().fill(OnvoColor.ring).frame(width: 9, height: 9)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

extension InboxEntry {
    var chat: ChatID? {
        switch content {
        case .direct(let chat): chat.chat
        case .group(let chat): chat.chat
        case .question, .sent: nil
        }
    }

    var isMuted: Bool {
        switch content {
        case .direct(let chat): chat.muted
        case .group(let chat): chat.muted
        case .question, .sent: false
        }
    }

    var unread: Int {
        switch content {
        case .direct(let chat): chat.unread
        case .group(let chat): chat.unread
        case .question, .sent: 0
        }
    }

    var mentionsViewer: Bool {
        if case .group(let chat) = content { return chat.mentionId != nil && chat.unread > 0 }
        return false
    }

    /// A muted chat stays quiet, whatever arrives in it.
    @MainActor func isUnread(_ inbox: InboxModel) -> Bool {
        if case .question(let question) = content { return inbox.isUnread(question) }
        return !isMuted && unread > 0
    }
}

/// What a row says, on screen and aloud.
@MainActor
struct InboxRowWords {
    /// What only this device knows about a chat. It matters more than the last message.
    enum Unsent { case failed, draft(String) }

    let title: String
    let badges: [BadgeMark]
    let time: String
    let preview: String
    let spoken: String
    let isFailed: Bool

    init(_ entry: InboxEntry, me: String?, isShare: Bool, isUnread: Bool, unsent: Unsent? = nil) {
        (title, badges) = Self.title(entry.content)
        time = entry.date == .distantPast ? "" : OnvoFormat.relative(entry.date)
        switch unsent {
        case .failed: (preview, isFailed) = (tr("inbox.message.notSent"), true)
        case .draft(let text): (preview, isFailed) = (tr("inbox.row.draft", ["text": text.replacingOccurrences(of: "\n", with: " ")]), false)
        case nil: (preview, isFailed) = (Self.text(InboxPreview(entry.content, me: me, isShare: isShare)), false)
        }

        var parts = [title, preview]
        if entry.date != .distantPast { parts.append(OnvoFormat.spoken(entry.date)) }
        if entry.isMuted {
            parts.append(tr("inbox.row.muted"))
        } else {
            if entry.unread > 0 {
                parts.append(tr("inbox.row.unreadCount", count: entry.unread))
            } else if isUnread {
                parts.append(tr("inbox.row.unread"))
            }
            if entry.mentionsViewer { parts.append(tr("inbox.row.mentioned")) }
        }
        spoken = parts.joined(separator: ", ")
    }

    private static func title(_ content: InboxEntry.Content) -> (String, [BadgeMark]) {
        switch content {
        case .direct(let chat): (chat.peer.name, chat.peer.badgeMarks)
        case .group(let chat): (chat.name, [])
        case .question(let question):
            if question.isAnonymous {
                (question.inboxName(tr("inbox.row.anonymous")), [])
            } else {
                name(question.author, or: "inbox.row.anonymous")
            }
        case .sent(let question): name(question.author, or: "inbox.someone")
        }
    }

    private static func name(_ author: Author?, or fallback: String) -> (String, [BadgeMark]) {
        author.map { ($0.name, $0.badgeMarks) } ?? (tr(fallback), [])
    }

    static func text(_ preview: InboxPreview) -> String {
        let text: String
        switch preview.line {
        case .text(let words): text = words
        case .game(let kind, let title): text = [kind.label, title.map(isolated)].compactMap { $0 }.joined(separator: " · ")
        case .attachment: text = tr("dm.attachment")
        case .removed: return tr("inbox.row.deleted")
        case .hidden: return tr("inbox.row.hidden")
        case .members(let count): return tr("inbox.group.memberCount", count: count)
        }
        switch preview.voice {
        case .none: return text
        case .own: return tr("inbox.row.you", ["text": text])
        case .named(let name): return isolated(name) + " · " + text
        }
    }

    /// A Latin name in an Arabic line must not turn the words around it.
    private static func isolated(_ text: String) -> String { "\u{2068}" + text + "\u{2069}" }
}

extension GameShareKind {
    @MainActor var label: String {
        switch self {
        case .game: tr("invite.as.game")
        case .invite: tr("invite.as.play")
        case .room: tr("invite.as.room")
        }
    }
}

/// The face of a row.
struct InboxPicture: View {
    let content: InboxEntry.Content
    static let size: CGFloat = 54

    var body: some View {
        switch content {
        case .direct(let chat): Avatar(url: chat.peer.avatarUrl, name: chat.peer.name, size: Self.size)
        case .group(let chat): GroupPicture(faces: chat.avatarUrls, size: Self.size)
        case .question(let question): SenderPicture(question: question, size: Self.size)
        case .sent(let question): Avatar(url: question.author?.avatarUrl, name: question.author?.name ?? "", size: Self.size)
        }
    }
}

/// Whoever asked.
struct SenderPicture: View {
    let question: Message
    var size: CGFloat = 44

    var body: some View {
        if let author = question.author, !question.isAnonymous, !author.isGuest {
            Avatar(url: author.avatarUrl, name: author.name, size: size)
        } else {
            GuestAvatar(author: question.author, size: size)
        }
    }
}

/// Two faces in the room of one, or people when nobody has a picture.
struct GroupPicture: View {
    let faces: [String]
    var size: CGFloat = 48

    var body: some View {
        if faces.count > 1 {
            let face = size * 0.68
            ZStack {
                Avatar(url: faces[1], name: "", size: face)
                    .frame(width: size, height: size, alignment: .topTrailing)
                Avatar(url: faces[0], name: "", size: face)
                    .background(OnvoColor.canvas, in: AvatarShape(faces[0]).inset(by: -2))
                    .frame(width: size, height: size, alignment: .bottomLeading)
            }
            .accessibilityHidden(true)
        } else {
            Image(onvo: .people, filled: true)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.5, height: size * 0.5)
                .foregroundStyle(OnvoColor.text)
                .frame(width: size, height: size)
                .background(OnvoColor.fill, in: Circle())
                .accessibilityHidden(true)
        }
    }
}

#if DEBUG
#Preview("Rows") {
    ScrollView {
        LazyVStack(spacing: 0) {
            ForEach(InboxSamples.entries) { InboxRow(entry: $0) }
        }
    }
    .previewsApp()
}

#Preview("Rows, Arabic, large") {
    ScrollView {
        LazyVStack(spacing: 0) {
            ForEach(InboxSamples.entries) { InboxRow(entry: $0) }
        }
    }
    .previewsApp()
    .environment(\.layoutDirection, .rightToLeft)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
