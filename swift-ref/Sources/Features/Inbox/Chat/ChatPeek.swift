import SwiftUI

/// The last messages of a chat under a long press in the list. Looking here is not reading:
/// nothing tells the other side, and nothing can be tapped.
struct ChatPeek: View {
    let entry: InboxEntry
    let chat: ChatID
    let api: OnvoAPI
    let viewer: String?
    @State private var lines: [ChatLine]?
    @State private var group: ChatGroup?
    @State private var theme: ChatSkin?

    /// More than fits. The oldest ones run out of the top.
    private static let count = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title.padding(OnvoSpacing.lg)
            Hairline()
            messages
                .padding(.horizontal, OnvoSpacing.lg)
                .padding(.bottom, OnvoSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .clipped()
        }
        // The system measures a preview once, before the messages are there.
        .frame(width: 340, height: 420)
        .background(ChatGround(look: ChatLook(theme), zoom: 0.9))
        .environment(\.chatLook, ChatLook(theme))
        .task { await load() }
    }

    private var title: some View {
        HStack(spacing: OnvoSpacing.md) {
            switch entry.content {
            case .direct(let chat):
                Avatar(url: chat.peer.avatarUrl, name: chat.peer.name, size: 32)
                MemberName(chat.peer.name, badges: chat.peer.badgeMarks, style: .headline)
            case .group(let chat):
                GroupPicture(faces: chat.avatarUrls, size: 32)
                Text(verbatim: chat.name).onvoFont(.headline).lineLimit(1)
            case .question, .sent: EmptyView()
            }
        }
        .foregroundStyle(OnvoColor.text)
    }

    @ViewBuilder
    private var messages: some View {
        if let lines {
            VStack(spacing: 0) {
                ForEach(lines) { line in
                    row(line).padding(.top, line.startsRun ? ChatLayout.gap : ChatLayout.run)
                }
            }
            // Its own height, so that a long chat is cut at the top and not squeezed.
            .fixedSize(horizontal: false, vertical: true)
        } else {
            ChatSkeleton().padding(.horizontal, -OnvoSpacing.lg)
        }
    }

    private func row(_ line: ChatLine) -> some View {
        VStack(alignment: .leading, spacing: ChatLayout.run) {
            if let name = name(over: line) {
                Text(verbatim: name).onvoFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
            }
            if line.message.removed {
                Text(tr("inbox.row.deleted")).onvoFont(.meta).italic().foregroundStyle(OnvoColor.textTertiary)
            } else {
                MessageBubble(line: line, scene: ChatScene(viewer: viewer, isGroup: group != nil), content: content(line.message),
                              quoteName: quoteName(line.message), onQuote: { _ in })
            }
        }
        .frame(maxWidth: .infinity, alignment: line.isMine ? .trailing : .leading)
        .padding(line.isMine ? .leading : .trailing, ChatLayout.free)
    }

    /// A card says what it is in words. Its live state belongs to the chat.
    private func content(_ message: ChatMessage) -> ChatContent {
        var content = ChatContent(message)
        if let card = content.card {
            let words = [card.kind.label, card.title].compactMap { $0 }.joined(separator: " · ")
            content.text = [content.text, words].compactMap { $0 }.joined(separator: "\n")
            content.card = nil
        }
        return content
    }

    private func name(over line: ChatLine) -> String? {
        guard let group, !line.isMine, line.startsRun, !line.message.removed else { return nil }
        return (line.message.author ?? group.members.first { $0.id == line.message.senderId })?.name ?? tr("inbox.someone")
    }

    private func quoteName(_ message: ChatMessage) -> String {
        guard let quote = message.reply else { return "" }
        return quote.senderId == viewer ? tr("inbox.message.you") : quote.author ?? tr("inbox.message.member")
    }

    // MARK: Loading

    private func load() async {
        let source = ChatSource(chat: chat, api: api)
        if let saved = await source.saved() { show(saved) }
        if let fresh = try? await source.page() { show(fresh) } else if lines == nil { showRow() }
    }

    private func show(_ answer: ChatSource.Answer) {
        group = answer.group
        theme = answer.group?.theme ?? answer.state?.theme ?? (answer.group == nil && answer.state == nil ? theme : nil)
        var history = ChatHistory()
        history.replace(with: [answer.page])
        lines = ChatTimeline.lines(Array(history.messages.suffix(Self.count)), chat: chat, viewer: viewer).map(\.unmarked)
    }

    /// Without a connection the row still knows the last message.
    private func showRow() {
        let last: ChatMessage? = switch entry.content {
        case .direct(let chat): chat.lastMessage
        case .group(let chat): chat.lastMessage
        case .question, .sent: nil
        }
        lines = ChatTimeline.lines(last.map { [$0] } ?? [], chat: chat, viewer: viewer).map(\.unmarked)
    }
}
