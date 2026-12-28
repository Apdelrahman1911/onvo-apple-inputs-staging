import Accessibility
import SwiftUI

/// One reply: who and when, the words, "Reply" below them and the heart at the end. Everything else is in the menu
/// of a long press.
struct ReplyRow: View {
    let reply: Message
    /// It answers another reply, and not the post.
    let isAnswer: Bool
    let mention: String?
    let threadOwner: Author?
    let isTinted: Bool
    let onReply: () -> Void
    private var commands = PostCommands()

    init(reply: Message, isAnswer: Bool, mention: String?, threadOwner: Author?, isTinted: Bool, onReply: @escaping () -> Void) {
        self.reply = reply
        self.isAnswer = isAnswer
        self.mention = mention
        self.threadOwner = threadOwner
        self.isTinted = isTinted
        self.onReply = onReply
    }

    var body: some View {
        ReplyLayout(author: reply.writer, isAnswer: isAnswer) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    words
                    PostMediaView(post: reply)
                    PostQuote(post: reply)
                }
                Button(action: onReply) {
                    Text(tr("games.replies.reply"))
                        .onvoLabelFont(.meta, weight: .semibold)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .frame(minHeight: 32)
                        .touchHeight(from: 32)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(tr("feed.a11y.replyTo", ["name": PostSpeech.name(reply.writer)]))
            }
        } menu: {
            PostMenuItems(post: reply, threadOwner: threadOwner, onReply: onReply)
        } trailing: {
            LikeButton(post: reply, look: .reply)
        }
        .background(isTinted ? OnvoColor.accentSoft : .clear)
        .onvoAnimation(OnvoMotion.fade, value: isTinted)
        .contentShape(Rectangle())
        .swipeToReply(isEnabled: true, action: onReply)
        .accessibilityElement(children: .contain)
    }

    private var isOwner: Bool { !reply.isGuestAuthor && threadOwner.map { !$0.isGuest && $0.id == reply.writer.id } ?? false }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            ReplyNameLine(author: reply.writer, createdAt: reply.createdAt, isOwner: isOwner)
            if case .revealed(let id?, _, _)? = reply.senderHint, reply.isGuestAuthor { SenderMark(id: id) }
            if let text = reply.body, !text.isEmpty { PostText(text: text, style: .callout, mention: mention, isCut: false) {} }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PostSpeech.words(reply, likes: commands.count(.like, reply), reposts: 0))
        .accessibilityActions { PostSpeechActions(post: reply, threadOwner: threadOwner, onReply: onReply) }
    }
}

/// Name, seal and time next to each other. The handle is on the profile, one tap away.
private struct ReplyNameLine: View {
    let author: Author
    let createdAt: String
    var isOwner = false

    var body: some View {
        HStack(spacing: 6) {
            if author.isGuest {
                Text(tr("guest.name")).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(1)
            } else {
                NavigationLink(value: Route.profile(author)) {
                    MemberName(author.name, badges: author.badgeMarks, style: .label).foregroundStyle(OnvoColor.text)
                }
                .buttonStyle(.pressable)
                .personMenu(author)
            }
            if isOwner {
                Text(tr("feed.thread.author"))
                    .onvoLabelFont(.caption, weight: .semibold)
                    .foregroundStyle(OnvoColor.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(OnvoColor.accentSoft, in: Capsule())
                    .fixedSize()
            }
            PostTime(createdAt: createdAt).fixedSize()
        }
    }
}

/// "View 3 replies" under a reply, and the way to close them again.
struct ReplyFold: View {
    let count: Int
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(isOpen ? tr("games.replies.hide") : tr("games.replies.view", count: count))
                    .onvoLabelFont(.meta, weight: .semibold)
                    .monospacedDigit()
                Icon(.chevronDown, size: 16).rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .foregroundStyle(OnvoColor.textSecondary)
            .frame(minHeight: 34)
            .touchHeight(from: 34)
        }
        .buttonStyle(.pressable)
        .padding(.leading, OnvoSpacing.page + ReplyLayoutSize.step)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Tells one guest from another. Only Plus members get it. The server sends the mark as it is shown, with its "#".
private struct SenderMark: View {
    let id: String

    var body: some View {
        Text(verbatim: OnvoFormat.leftToRight(id))
            .lineLimit(1)
            .onvoLabelFont(.caption, weight: .semibold)
            .monospacedDigit()
            .foregroundStyle(OnvoColor.textSecondary)
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(OnvoColor.fill, in: Capsule())
            .accessibilityLabel(tr("feed.card.senderId", ["id": id.replacingOccurrences(of: "#", with: "")]))
    }
}

enum ReplyLayoutSize {
    static let face: CGFloat = 36
    static let answerFace: CGFloat = 28
    static let gap: CGFloat = 10
    /// An answer starts where the words above it start.
    static let step = face + gap
}

/// Face, words and the indentation that stored and unsent replies share.
private struct ReplyLayout<Content: View, Menu: View, Trailing: View>: View {
    let author: Author
    let isAnswer: Bool
    @ViewBuilder let content: () -> Content
    @ViewBuilder let menu: () -> Menu
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(alignment: .top, spacing: ReplyLayoutSize.gap) {
            HStack(alignment: .top, spacing: ReplyLayoutSize.gap) {
                PostFace(author: author, size: isAnswer ? ReplyLayoutSize.answerFace : ReplyLayoutSize.face)
                content().frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.lg))
            // Not on the heart: a long press there shows who liked it.
            .contextMenu(menuItems: menu)
            trailing()
        }
        .padding(.leading, isAnswer ? step : 0)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.md)
    }

    /// Large text needs the width more than the reader needs the steps.
    private var step: CGFloat { textSize.isAccessibilitySize ? OnvoSpacing.lg : ReplyLayoutSize.step }
}

/// A reply on its way. It looks like the real one, only paler, until the server has it.
struct PendingReplyRow: View {
    let reply: PendingReply
    let isAnswer: Bool
    let mention: String?
    let onRetry: () -> Void
    let onCancel: () -> Void
    @State private var mayRetry = true

    var body: some View {
        ReplyLayout(author: reply.author, isAnswer: isAnswer) {
            VStack(alignment: .leading, spacing: 4) {
                ReplyNameLine(author: reply.author, createdAt: "")
                PostText(text: reply.body, style: .callout, mention: mention, isCut: false) {}
                status
            }
        } menu: { EmptyView() } trailing: { EmptyView() }
        .opacity(reply.hasFailed ? 1 : 0.55)
        .onvoAnimation(OnvoMotion.control, value: reply.state)
        .task(id: reply.state) { await waitForRetry() }
        .onChange(of: reply.hasFailed) { _, hasFailed in
            if hasFailed { AccessibilityNotification.Announcement(tr("feed.thread.failed")).post() }
        }
    }

    @ViewBuilder
    private var status: some View {
        if reply.hasFailed {
            FlowLayout(spacing: OnvoSpacing.sm, lineSpacing: 0) {
                HStack(spacing: 5) {
                    Icon(.alert, size: 16, relativeTo: .footnote)
                    Text(tr("feed.thread.failed")).onvoFont(.meta, weight: .semibold)
                }
                .foregroundStyle(OnvoColor.danger)
                .frame(minHeight: OnvoSize.touch)
                OnvoButton(tr("timeline.retry"), kind: .secondary, size: .small, action: onRetry).disabled(!mayRetry)
                OnvoButton(tr("confirm.cancel"), kind: .plain, size: .small, action: onCancel)
            }
        } else {
            Text(tr("feed.thread.sending"))
                .onvoFont(.caption)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(minHeight: 28)
        }
    }

    /// The server counts refused attempts too, so trying again at once would only take longer.
    private func waitForRetry() async {
        guard case .failed(let date?) = reply.state, date > .now else { return mayRetry = true }
        mayRetry = false
        try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow))
        if !Task.isCancelled { mayRetry = true }
    }
}
