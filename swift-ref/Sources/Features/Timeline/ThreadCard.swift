import SwiftUI
import UIKit

/// A timeline thread card: optional anonymous question (connector-line style)
/// above the author's answer, with engagement actions and a native context menu
/// (the web kebab menu). Engagement is display-only this phase; optimistic
/// mutation arrives with the engagement module.
struct ThreadCard: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.colorScheme) private var scheme
    let thread: Thread
    var onLike: () -> Void = {}
    var onBookmark: () -> Void = {}
    var onRepost: () -> Void = {}
    var onDeleted: () -> Void = {}
    @State private var showReport = false
    @State private var showShare = false
    @State private var showQuote = false
    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var interactions: InteractionsRequest?

    private var isOwn: Bool { thread.author.id == model.status?.user.id && model.status != nil }

    private var answer: Message { thread.answer }
    private var shareURL: URL? {
        URL(string: OnvoConfig.webBaseURL.absoluteString + "/thread/" + thread.postId)
    }
    private var shareText: String {
        if let q = thread.question?.body, !q.isEmpty { return q }
        return answer.body ?? ""
    }

    var body: some View {
        actionSheets(card)
            // Cache the thread so tapping it renders the detail instantly from
            // this data while the full thread (with replies) loads.
            .onAppear { ThreadCache.shared.put(thread) }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            if let reposter = thread.repostedBy {
                Label(tr("post.repost") + " · @\(reposter.username)", systemImage: "arrow.2.squarepath")
                    .font(.caption).foregroundStyle(.secondary)
            }
            // Tapping the content opens the thread; the menu + engagement
            // buttons live outside the link so they stay independently tappable.
            NavigationLink(value: Route.thread(postId: thread.postId, messageId: answer.isRoot == false ? answer.id : nil)) { postContent }
                .buttonStyle(.plain)
            engagementRow
        }
        .padding(OnvoSpacing.lg)
        .background(cardFill,
                    in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
        // Twitter-style long-press: a live preview of the post above the actions.
        .contextMenu { postActions } preview: { contextPreview }
    }

    /// Card surface — shared with inbox + notification rows via the design system
    /// so the three never drift (see OnvoColor.cardFill).
    private var cardFill: Color { OnvoColor.cardFill(scheme) }

    /// The post's read content — shared by the tappable card and the long-press
    /// preview. Q&A posts read as two stacked rows (guest question, then the
    /// author's answer): same avatar + name size, each row's text in the column
    /// under its name, with a connector rail running avatar → avatar.
    private var postContent: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            if let question = thread.question {
                // Tight group so the rail runs continuously between the avatars.
                VStack(alignment: .leading, spacing: 0) {
                    questionRow(question)
                    answerRow
                }
            } else {
                answerRow
            }
            if let quote = answer.quote { QuotedPost(quote: quote) }
            if answer.mediaUrl != nil || answer.mediaType != nil {
                MediaEmbed(url: answer.mediaUrl ?? "", type: answer.mediaType, media: answer.media)
            }
        }
    }

    /// Avatar size shared by the question and answer rows so they line up.
    private let actorAvatar: CGFloat = 38

    private var contextPreview: some View {
        postContent
            .padding(OnvoSpacing.lg)
            .frame(width: 360, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
    }

    // MARK: Question

    /// The originating question: avatar + sender + question text, the text
    /// sitting in the column under the name (same shape as the answer row).
    /// Identity is driven entirely by `question.author` — the API returns the
    /// real sender for non-anon questions and the canned guest identity for
    /// anon ones, so this row has no `if (isAnonymous)` branch and no hardcoded
    /// "ONVO Guest" name/avatar. Non-anon senders are tappable (open profile).
    private func questionRow(_ question: Message) -> some View {
        let author = question.author
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            // Avatar + a connector rail centred beneath it that fills down to the
            // answer avatar (Threads-style avatar → avatar link).
            VStack(spacing: 4) {
                Avatar(url: author?.avatarUrl, name: author?.name ?? "", size: actorAvatar,
                       isGuest: question.isAnonymous && author?.avatarUrl == nil)
                Rectangle().fill(Color.primary.opacity(0.12))
                    .frame(width: 2).frame(maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if let author, !question.isAnonymous, !author.username.isEmpty {
                        NavigationLink(value: Route.profile(username: author.username)) {
                            Text(author.name).font(.subheadline.weight(.semibold))
                                .lineLimit(1).truncationMode(.tail)
                        }.buttonStyle(.plain)
                    } else {
                        Text(author?.name ?? tr("guest.name")).font(.subheadline.weight(.semibold))
                            .lineLimit(1).truncationMode(.tail)
                    }
                    // No ⋯ on the question row → the guest's timestamp is hard-right.
                    Spacer(minLength: OnvoSpacing.sm)
                    Text(RelativeTime.short(question.createdAt))
                        .font(.footnote).foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize().layoutPriority(1)
                }
                if let body = question.body {
                    Text(body).font(.subheadline).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
                if (question.mediaUrl != nil || question.media != nil), !question.flagged {
                    MediaEmbed(url: question.mediaUrl ?? "", type: question.mediaType, maxHeight: 200, media: question.media)
                }
            }
            // Fill width (no trailing Spacer) so the guest timestamp is flush-right,
            // in the same right column as the answer row's ⋯.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, OnvoSpacing.xl)   // lengthen the rail + breathing room
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Answer

    /// The author's answer, mirroring the question row: same avatar + name size,
    /// the answer body in the column under the name (aligned with the question text).
    private var answerRow: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Avatar(url: thread.author.avatarUrl, name: thread.author.name, size: actorAvatar)
            VStack(alignment: .leading, spacing: 4) {
                // Name · verified · @handle · time all on one line, the handle the
                // same size as the name (Twitter-style), not stacked beneath it.
                // Timestamp is a SEPARATE Text pinned to the right so it stays
                // visible even when the name + username truncate: they share
                // `truncationMode = .tail` and don't compress the timestamp
                // (which has `layoutPriority(1)` and no truncation of its own).
                HStack(spacing: 5) {
                    Text(thread.author.name).font(.subheadline.weight(.semibold))
                        .lineLimit(1).truncationMode(.tail)
                    if thread.author.isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline).foregroundStyle(OnvoColor.verified)
                            .layoutPriority(1)
                    }
                    Text("@\(thread.author.username)")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.tail)
                    // Gap after the username, then the time + ⋯ clustered at the
                    // right: ⋯ is the last element (flush with the bookmark below),
                    // the small timestamp sits directly to its left.
                    Spacer(minLength: OnvoSpacing.sm)
                    Text(RelativeTime.short(thread.createdAt))
                        .font(.footnote).foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize().layoutPriority(1)
                        .padding(.trailing, 6)   // a bit more breathing room before the ⋯
                    menu
                }
                if !answer.isPublic {
                    Label(tr(answer.visibility == "followers" ? "compose.followers" : "compose.private"), systemImage: "lock")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let body = answer.body, !body.isEmpty {
                    Text(body).font(.subheadline)   // compact timeline size (the detail keeps .body)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
            }
            // Fill the remaining width (NO trailing Spacer competing for space) so
            // the ⋯ sits flush at the card's right edge, aligned with the bookmark.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The post actions, shared by the tap kebab (`Menu`) and the long-press
    /// native context menu (`.contextMenu`).
    @ViewBuilder private var postActions: some View {
        if answer.canRepost {
            Button { showQuote = true } label: { Label(tr("postMenu.quote"), systemImage: "quote.bubble") }
        }
        Button {
            interactions = InteractionsRequest(messageId: answer.id, initial: .likes,
                                                likeCount: answer.counts.likes, repostCount: answer.counts.reposts)
        } label: {
            Label(tr("postMenu.viewInteractions"), systemImage: "person.2")
        }
        if answer.isPublic {
            Button { showShare = true } label: { Label(tr("share.title"), systemImage: "square.and.arrow.up") }
            Button { if let shareURL { UIPasteboard.general.string = shareURL.absoluteString } } label: {
                Label(tr("postMenu.copyLink"), systemImage: "link")
            }
        }
        Divider()
        if isOwn {
            Button { showEdit = true } label: { Label(tr("postMenu.edit"), systemImage: "pencil") }
            Button(role: .destructive) { confirmDelete = true } label: { Label(tr("postMenu.delete"), systemImage: "trash") }
                .tint(.red)
        } else {
            Button {
                Task {
                    do { try await model.api.users.mute(userId: thread.author.id) }
                    catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
                }
            } label: {
                Label(tr("postMenu.block", ["username": thread.author.username]), systemImage: "hand.raised")
            }
            Button(role: .destructive) { showReport = true } label: { Label(tr("postMenu.report"), systemImage: "flag") }
                .tint(.red)
        }
    }

    private var menu: some View {
        Menu { postActions } label: {
            // Match the engagement-row icons (share/bookmark) exactly — same font,
            // colour, no centering frame — so the ⋯ lines up flush-right with the
            // bookmark directly below it.
            Image(systemName: "ellipsis")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                // The ellipsis glyph reaches ~2pt closer to its box edge than the
                // bookmark's, so it optically overshoots when flush-right. Nudge it
                // back 2pt to line the ⋯ up exactly over the bookmark below.
                .padding(.trailing, 2)
                .contentShape(Rectangle())
        }
    }

    /// All the action sheets, attached once to the card so either the kebab or
    /// the long-press context menu can trigger them.
    private func actionSheets(_ content: some View) -> some View {
        content
            .sheet(isPresented: $showReport) { ReportSheet(targetType: .message, targetId: answer.id) }
            .sheet(isPresented: $showShare) {
                if let shareURL {
                    ShareSheet(url: shareURL, kind: .post, text: shareText,
                               avatarUrl: thread.author.avatarUrl, displayName: thread.author.name,
                               username: thread.author.username, verified: thread.author.isVerified,
                               bodyText: answer.body, question: thread.question?.body)
                }
            }
            .sheet(isPresented: $showQuote) { QuoteComposer(message: answer) }
            .sheet(isPresented: $showEdit) { EditMessageSheet(message: answer) }
            .sheet(item: $interactions) { req in InteractionsSheet(request: req) }
            .alert(tr("confirm.deletePostTitle"), isPresented: $confirmDelete) {
                Button(tr("confirm.delete"), role: .destructive) {
                    Task {
                        do { try await model.api.messages.remove(ids: [answer.id]); onDeleted() }
                        catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
                    }
                }
                Button(tr("common.cancel"), role: .cancel) {}
            } message: { Text(tr("confirm.deletePostBody")) }
    }

    // MARK: Engagement

    private var engagementRow: some View {
        HStack(spacing: OnvoSpacing.xl) {
            NavigationLink(value: Route.thread(postId: thread.postId, messageId: answer.isRoot == false ? answer.id : nil)) {
                engagement("bubble.right", count: answer.counts.replies, active: false)
            }
            .buttonStyle(.plain)
            if answer.canRepost {
                Button(action: onRepost) {
                    engagement("arrow.2.squarepath", count: answer.counts.reposts, active: answer.viewer.reposted,
                               activeColor: OnvoColor.repostActive)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: answer.viewer.reposted)
            }
            Button(action: onLike) {
                engagement(answer.viewer.liked ? "heart.fill" : "heart", count: answer.counts.likes,
                           active: answer.viewer.liked, activeColor: OnvoColor.likeActive)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: answer.viewer.liked)
            Spacer()
            if answer.isPublic {
                Button { showShare = true } label: {
                    Image(systemName: "square.and.arrow.up").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Button(action: onBookmark) {
                Image(systemName: answer.viewer.bookmarked ? "bookmark.fill" : "bookmark")
                    .foregroundStyle(answer.viewer.bookmarked ? OnvoColor.brand : .secondary)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: answer.viewer.bookmarked)
        }
        .font(.subheadline)
        .padding(.top, 2)
    }

    private func engagement(_ symbol: String, count: Int, active: Bool, activeColor: Color = OnvoColor.brand) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            if count > 0 { Text(count.formatted(.number.notation(.compactName))) }
        }
        .foregroundStyle(active ? activeColor : .secondary)
    }
}
