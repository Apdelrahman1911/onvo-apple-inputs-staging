import SwiftUI
import UIKit
import Observation

extension Notification.Name {
    /// Posted with `userInfo["postId"]` when a reply lands, so a visible feed /
    /// profile can bump that post's reply count without a refetch.
    static let onvoReplyAdded = Notification.Name("onvo.replyAdded")
}

@MainActor @Observable
final class ThreadDetailModel {
    enum LoadState: Equatable { case loading, loaded, failed(String) }
    private(set) var thread: Thread?
    private(set) var sentMessageId: String?
    private var revision = 0
    private var receivedDuringLoad: [Message]?
    private(set) var state: LoadState = .loading

    func load(_ api: OnvoAPI, postId: String) async {
        revision += 1
        let token = revision
        receivedDuringLoad = []
        defer { if token == revision { receivedDuringLoad = nil } }
        // A cached answer ID helps interpret legacy threads, but access may
        // have changed. Wait for the API before rendering the post body.
        let knownAnswer = thread?.answer.id ?? ThreadCache.shared.answerId(postId)
        if thread == nil { state = .loading }
        do {
            let messages = try await api.posts.thread(postId: postId)
            guard revision == token else { return }
            if var t = ThreadAdapter.thread(from: messages, knownAnswerId: knownAnswer) {
                for reply in receivedDuringLoad ?? [] { t.insertReply(reply) }
                receivedDuringLoad = nil
                thread = t
                ThreadCache.shared.put(t)
                state = .loaded
                // Feed engagement signal: this thread was opened.
                if let id = Int(t.answer.id) {
                    try? await api.timeline.recordEvents([.init(id: id, type: "open", dwell_ms: nil)])
                }
            } else {
                thread = nil
                state = .failed(tr("toast.networkError"))
            }
        } catch let error as APIError {
            guard revision == token else { return }
            if error.httpStatus == 404 || error.httpStatus == 403 {
                ThreadCache.shared.remove(postId)
                thread = nil
            }
            if thread == nil { state = .failed(error.message) }
        } catch {
            guard revision == token else { return }
            if thread == nil { state = .failed(tr("toast.networkError")) }
        }
    }

    func toggleBookmark(_ api: OnvoAPI) async {
        guard var t = thread else { return }
        let was = t.answer.viewer.bookmarked
        t.answer.viewer.bookmarked = !was; thread = t
        do {
            let b = was ? try await api.engage.unbookmark(messageId: t.answer.id)
                        : try await api.engage.bookmark(messageId: t.answer.id)
            if var cur = thread { cur.answer.viewer.bookmarked = b; thread = cur }
        } catch {
            if var cur = thread { cur.answer.viewer.bookmarked = was; thread = cur }
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func toggleRepost(_ api: OnvoAPI) async {
        guard var t = thread else { return }
        let was = t.answer.viewer.reposted
        t.answer.viewer.reposted = !was
        t.answer.counts.reposts = max(0, t.answer.counts.reposts + (was ? -1 : 1)); thread = t
        do {
            if was { try await api.messages.unrepost(messageId: t.answer.id) }
            else { _ = try await api.messages.repost(messageId: t.answer.id) }
        } catch {
            if var cur = thread {
                cur.answer.viewer.reposted = was
                cur.answer.counts.reposts = max(0, cur.answer.counts.reposts + (was ? 1 : -1)); thread = cur
            }
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    /// An optimistic reply shown immediately (dimmed while sending, error+retry on
    /// failure) before the server confirms it.
    struct PendingReply: Identifiable, Equatable {
        let id: String
        let body: String
        let parentMessageId: String?
        var isAnonymous: Bool = false
        var failed: Bool
    }
    private(set) var pending: [PendingReply] = []

    func reply(_ api: OnvoAPI, body: String, parentMessageId: String? = nil, isAnonymous: Bool = false) async {
        let p = PendingReply(id: UUID().uuidString, body: body, parentMessageId: parentMessageId, isAnonymous: isAnonymous, failed: false)
        pending.append(p)
        await deliver(api, p.id)
    }

    func retryPending(_ api: OnvoAPI, _ id: String) async { await deliver(api, id) }
    func cancelPending(_ id: String) { pending.removeAll { $0.id == id } }

    private func deliver(_ api: OnvoAPI, _ id: String) async {
        guard let idx = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[idx].failed = false
        let p = pending[idx]
        guard let t = thread else { return }
        do {
            let msg = try await api.posts.reply(postId: t.postId, body: p.body, parentMessageId: p.parentMessageId, isAnonymous: p.isAnonymous)
            pending.removeAll { $0.id == id }
            if var cur = thread {
                receivedDuringLoad?.append(msg)
                sentMessageId = msg.id
                cur.insertReply(msg)
                thread = cur
                // Keep the rest of the app in sync: refresh the shared thread cache
                // and tell any visible feed/profile to bump this post's reply count.
                // Event-driven — costs nothing until a reply actually lands.
                ThreadCache.shared.put(cur)
                if msg.parentMessageId == cur.answer.id {
                    NotificationCenter.default.post(name: .onvoReplyAdded, object: nil, userInfo: ["postId": cur.postId])
                }
            }
        } catch {
            if let i = pending.firstIndex(where: { $0.id == id }) { pending[i].failed = true }
        }
    }

    func toggleLike(_ api: OnvoAPI) async {
        guard var t = thread else { return }
        let was = t.answer.viewer.liked
        t.answer.viewer.liked = !was
        t.answer.counts.likes = max(0, t.answer.counts.likes + (was ? -1 : 1))
        thread = t
        do {
            let liked = was ? try await api.engage.unlike(messageId: t.answer.id)
                            : try await api.engage.like(messageId: t.answer.id)
            if var cur = thread { cur.answer.viewer.liked = liked; thread = cur }
        } catch {
            if var cur = thread {
                cur.answer.viewer.liked = was
                cur.answer.counts.likes = max(0, cur.answer.counts.likes + (was ? 1 : -1))
                thread = cur
            }
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
}

/// Full thread, Twitter/X-style: the focused post big and edge-to-edge (no
/// card), then its threaded replies, with a clean pinned reply bar.
struct ThreadDetailView: View {
    let postId: String
    var focusMessageId: String? = nil
    @Environment(AppModel.self) private var model
    @State private var vm = ThreadDetailModel()
    @State private var draft = ""
    @State private var sending = false
    @State private var replyAnon = false
    @State private var interactions: InteractionsRequest?
    @State private var showReport = false
    @State private var showShare = false
    @State private var showEdit = false
    @State private var replyingTo: Message?
    @State private var visibleReplies = 8
    @FocusState private var composerFocused: Bool
    private var isOwnAnswer: Bool { vm.thread?.answer.author?.id == model.status?.user.id && model.status != nil }

    var body: some View {
        Group {
            switch vm.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ContentUnavailableView(message, systemImage: "exclamationmark.bubble")
            case .loaded:
                if let thread = vm.thread {
                    VStack(spacing: 0) {
                        detail(thread)
                        composer
                    }
                }
            }
        }
        .navigationTitle(tr("post.thread"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .background(Color(.systemBackground).ignoresSafeArea())
        .toolbar {
            if let answer = vm.thread?.answer {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if answer.isPublic, let url = URL(string: OnvoConfig.webBaseURL.absoluteString + "/thread/" + postId) {
                            ShareLink(item: url) { Label(tr("share.title"), systemImage: "square.and.arrow.up") }
                            Button { UIPasteboard.general.string = url.absoluteString } label: { Label(tr("share.copyLink"), systemImage: "link") }
                        }
                        if isOwnAnswer {
                            Button { showEdit = true } label: { Label(tr("profile.edit"), systemImage: "pencil") }
                        }
                        Button(role: .destructive) { showReport = true } label: { Label(tr("report.title"), systemImage: "flag") }
                    } label: { Image(systemName: "ellipsis") }
                    .disabled(answer.id.isEmpty)
                }
            }
        }
        .sheet(item: $interactions) { req in InteractionsSheet(request: req) }
        .sheet(isPresented: $showReport) {
            if let answer = vm.thread?.answer { ReportSheet(targetType: .message, targetId: answer.id) }
        }
        .sheet(isPresented: $showShare) {
            if let url = URL(string: OnvoConfig.webBaseURL.absoluteString + "/thread/" + postId),
               let t = vm.thread {
                ShareSheet(url: url, kind: .post, text: t.answer.body ?? "",
                           avatarUrl: t.author.avatarUrl, displayName: t.author.name,
                           username: t.author.username, verified: t.author.isVerified,
                           bodyText: t.answer.body, question: t.question?.body)
            }
        }
        .sheet(isPresented: $showEdit) {
            if let answer = vm.thread?.answer {
                EditMessageSheet(message: answer) { Task { await vm.load(model.api, postId: postId) } }
            }
        }
        .task { await vm.load(model.api, postId: postId) }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let replyingTo {
                HStack(spacing: 6) {
                    Text(tr("replyModal.replyingTo", ["name": replyingTo.author?.name ?? tr("guest.name")]))
                        .font(.caption).foregroundStyle(.secondary)
                    Button { self.replyingTo = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                    Spacer()
                }
            }
            HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                IdentityAvatarButton(isAnonymous: $replyAnon,
                                     avatarUrl: model.status?.user.avatarUrl,
                                     name: model.status?.user.displayName ?? model.status?.user.username ?? "")
                TextField(replyAnon ? tr("compose.replyPlaceholderAnon") : tr("compose.replyPlaceholder"),
                          text: $draft, axis: .vertical)
                    .lineLimit(1...5).focused($composerFocused)
                    .frame(maxWidth: .infinity).autoDirection(draft)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: Capsule())
                Button(action: send) {
                    Group {
                        if sending { ProgressView().tint(.white) }
                        else { Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(.white) }
                    }
                    .frame(width: 38, height: 38).glass(.tinted(OnvoColor.brand), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || sending)
            }
        }
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.top, OnvoSpacing.sm)
        .padding(.bottom, OnvoSpacing.xs)
        .background(Color(.systemBackground))
    }

    private func send() {
        let body = draft.trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty, !sending else { return }
        let parent = replyingTo?.id
        let anon = replyAnon
        draft = ""; replyingTo = nil; sending = true
        // Optimistic: vm appends a pending (dimmed) reply right away; the button
        // shows a spinner + disables until the send resolves.
        Task { await vm.reply(model.api, body: body, parentMessageId: parent, isAnonymous: anon); sending = false }
    }

    /// A reply tree node — a confirmed reply or an optimistic pending one — with
    /// its nesting depth.
    private enum ReplyEntry: Identifiable {
        case reply(Message, Int)
        case pending(ThreadDetailModel.PendingReply, Int)
        var id: String {
            switch self { case .reply(let m, _): "r-\(m.id)"; case .pending(let p, _): "p-\(p.id)" }
        }
        var depth: Int { switch self { case .reply(_, let d): d; case .pending(_, let d): d } }
        var isPending: Bool { if case .pending = self { return true }; return false }
    }

    private func replyEntries(_ thread: Thread) -> [ReplyEntry] {
        let pending = Dictionary(grouping: vm.pending) { $0.parentMessageId ?? thread.answer.id }
        var out: [ReplyEntry] = []
        for (reply, depth) in thread.orderedReplies() {
            out.append(.reply(reply, depth))
            for draft in pending[reply.id] ?? [] {
                out.append(.pending(draft, min(2, depth + 1)))
            }
        }
        let parents = Set(thread.replies.map(\.id))
        for draft in vm.pending where !parents.contains(draft.parentMessageId ?? thread.answer.id) {
            out.append(.pending(draft, 0))
        }
        return out
    }

    @ViewBuilder private func replyEntryRow(_ entry: ReplyEntry) -> some View {
        switch entry {
        case .reply(let m, let d):
            ReplyRow(message: m, depth: d) { replyingTo = m; composerFocused = true }
                .padding(.horizontal, OnvoSpacing.lg).padding(.vertical, OnvoSpacing.sm)
        case .pending(let p, let d):
            // An anonymous reply must preview as the guest identity, not your
            // account — otherwise it flips from you → anon once the server confirms.
            PendingReplyRow(text: p.body, author: p.isAnonymous ? nil : model.status?.user,
                            isAnonymous: p.isAnonymous, depth: d, failed: p.failed,
                            onRetry: { Task { await vm.retryPending(model.api, p.id) } },
                            onCancel: { vm.cancelPending(p.id) })
                .padding(.horizontal, OnvoSpacing.lg).padding(.vertical, OnvoSpacing.sm)
        }
    }

    private func detail(_ thread: Thread) -> some View {
        let all = replyEntries(thread)
        let focus = (vm.sentMessageId ?? focusMessageId).map { "r-\($0)" }
        let position = all.firstIndex { $0.id == focus }
        let target = position.map { all[$0].id }
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let question = thread.question {
                        QuestionBlock(question: question)
                            .padding(.horizontal, OnvoSpacing.lg)
                            .padding(.top, OnvoSpacing.md)
                        // Rail from the question avatar down into the answer avatar.
                        Rectangle().fill(Color.primary.opacity(0.15))
                            .frame(width: 2, height: 12)
                            .padding(.leading, OnvoSpacing.lg + 22)
                    }
                    FocusedPost(
                        thread: thread,
                        onReply: { replyingTo = nil; composerFocused = true },
                        onLike: { Task { await vm.toggleLike(model.api) } },
                        onBookmark: { Task { await vm.toggleBookmark(model.api) } },
                        onRepost: { Task { await vm.toggleRepost(model.api) } },
                        onLikers: {
                            interactions = InteractionsRequest(messageId: thread.answer.id, initial: .likes,
                                                               likeCount: thread.answer.counts.likes, repostCount: thread.answer.counts.reposts)
                        },
                        onReposters: {
                            interactions = InteractionsRequest(messageId: thread.answer.id, initial: .reposts,
                                                               likeCount: thread.answer.counts.likes, repostCount: thread.answer.counts.reposts)
                        },
                        onShare: { showShare = true }
                    )
                    if !thread.replies.isEmpty || !vm.pending.isEmpty {
                        Text(tr("thread.repliesCount", ["count": thread.replies.count]))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, OnvoSpacing.lg)
                            .padding(.top, OnvoSpacing.md).padding(.bottom, OnvoSpacing.xs)
                        let count = max(visibleReplies, (position ?? -1) + 1)
                        let shown = Array(all.prefix(count))
                        let shownIds = Set(shown.map(\.id))
                        // Pending past the cap still show, so you always see a reply you just sent.
                        let leftoverPending = all.filter { $0.isPending && !shownIds.contains($0.id) }
                        let hidden = all.count - shown.count - leftoverPending.count
                        // A divider separates ROOT reply threads only — nested replies
                        // (reply-to-reply) flow together without lines between them.
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                            VStack(alignment: .leading, spacing: 0) {
                                if index > 0, entry.depth == 0 { Divider().padding(.leading, OnvoSpacing.lg) }
                                replyEntryRow(entry)
                                    .background(entry.id == target ? OnvoColor.brand.opacity(0.09) : Color.clear)
                            }
                            .id(entry.id)
                        }
                        if hidden > 0 {
                            Button { withAnimation { visibleReplies = count + 10 } } label: {
                                Text("+ \(hidden)").font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                            }
                            .buttonStyle(.plain).foregroundStyle(OnvoColor.brand)
                        }
                        ForEach(leftoverPending) { entry in
                            Divider().padding(.leading, OnvoSpacing.lg)
                            replyEntryRow(entry)
                        }
                    }
                    Color.clear.frame(height: OnvoSpacing.md)
                }
            }
            .task(id: target) {
                guard let target else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                proxy.scrollTo(target, anchor: .center)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await vm.load(model.api, postId: postId) }
    }
}

private struct QuestionBlock: View {
    let question: Message
    var body: some View {
        // Identity from the API (`question.author`) — real sender for a non-anon
        // question, canned guest identity for anon. No client-side "ONVO Guest"
        // fabrication and no `isAnonymous`-branched avatar/name here.
        let author = question.author
        // Plain, container-less row — reads exactly like the parent tweet stacked
        // above the focused post (no card fill), with a connector rail running
        // from the sender's avatar down into the answer avatar below.
        HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            VStack(spacing: 4) {
                Avatar(url: author?.avatarUrl, name: author?.name ?? "", size: 46,
                       isGuest: question.isAnonymous && author?.avatarUrl == nil)
                Rectangle().fill(Color.primary.opacity(0.15))
                    .frame(width: 2).frame(maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let author, !question.isAnonymous, !author.username.isEmpty {
                    NavigationLink(value: Route.profile(username: author.username)) {
                        Text(author.name).font(.subheadline.weight(.semibold))
                    }.buttonStyle(.plain)
                } else {
                    Text(author?.name ?? tr("guest.name")).font(.subheadline.weight(.semibold))
                }
                if let body = question.body {
                    Text(body).font(.callout).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
                if (question.mediaUrl != nil || question.media != nil), !question.flagged {
                    MediaEmbed(url: question.mediaUrl ?? "", type: question.mediaType, maxHeight: 200, media: question.media)
                }
            }
            .padding(.bottom, OnvoSpacing.sm)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The opened post, X-style: full-bleed (no card), big body, evenly-spread
/// action row between hairline rules.
private struct FocusedPost: View {
    let thread: Thread
    let onReply: () -> Void
    let onLike: () -> Void
    let onBookmark: () -> Void
    let onRepost: () -> Void
    let onLikers: () -> Void
    let onReposters: () -> Void
    var onShare: () -> Void = {}
    private var answer: Message { thread.answer }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                NavigationLink(value: Route.profile(username: thread.author.username)) {
                    HStack(spacing: OnvoSpacing.sm) {
                        Avatar(url: thread.author.avatarUrl, name: thread.author.name, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(thread.author.name).font(.headline)
                                if thread.author.isVerified {
                                    Image(systemName: "checkmark.seal.fill").font(.footnote).foregroundStyle(OnvoColor.verified)
                                }
                            }
                            Text("@\(thread.author.username)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)

                if let body = answer.body, !body.isEmpty {
                    Text(body).font(.title3).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
                if let quote = answer.quote { QuotedPost(quote: quote) }
                if answer.mediaUrl != nil || answer.mediaType != nil {
                    MediaEmbed(url: answer.mediaUrl ?? "", type: answer.mediaType, media: answer.media)
                }
                if !answer.isPublic {
                    Label(tr(answer.visibility == "followers" ? "compose.followers" : "compose.private"), systemImage: "lock")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(RelativeTime.full(thread.createdAt)).font(.footnote).foregroundStyle(.secondary)

                // Stats line, X-style: bold count + muted label.
                if answer.counts.likes > 0 || answer.counts.reposts > 0 {
                    HStack(spacing: OnvoSpacing.lg) {
                        if answer.counts.reposts > 0 {
                            Button(action: onReposters) { stat(answer.counts.reposts, tr("post.reposts")) }.buttonStyle(.plain)
                        }
                        if answer.counts.likes > 0 {
                            Button(action: onLikers) { stat(answer.counts.likes, tr("post.likes")) }.buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .font(.subheadline)
                }
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.top, OnvoSpacing.md)
            .padding(.bottom, OnvoSpacing.md)

            Divider()
            HStack {
                actionButton("bubble.left", active: false, tint: .secondary, action: onReply)
                Spacer()
                if answer.canRepost {
                    actionButton("arrow.2.squarepath", active: answer.viewer.reposted, tint: OnvoColor.repostActive, action: onRepost)
                    Spacer()
                }
                actionButton(answer.viewer.liked ? "heart.fill" : "heart", active: answer.viewer.liked, tint: OnvoColor.likeActive, action: onLike)
                Spacer()
                if answer.isPublic {
                    actionButton("square.and.arrow.up", active: false, tint: .secondary, action: onShare)
                    Spacer()
                }
                actionButton(answer.viewer.bookmarked ? "bookmark.fill" : "bookmark",
                             active: answer.viewer.bookmarked, tint: OnvoColor.brand, action: onBookmark)
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.vertical, OnvoSpacing.md)
            Divider()
        }
    }

    private func stat(_ count: Int, _ label: String) -> Text {
        Text("\(count) ").fontWeight(.bold).foregroundStyle(.primary)
            + Text(label).foregroundStyle(.secondary)
    }

    private func actionButton(_ icon: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(active ? tint : .secondary)
                .frame(width: 44, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: active)
    }
}

private struct ReplyRow: View {
    @Environment(AppModel.self) private var model
    let message: Message
    var depth: Int = 0
    var onReply: () -> Void = {}
    private var indent: CGFloat { CGFloat(min(depth, 5)) * 16 }
    // An anonymous reply is shown as the guest no matter what the server sends in
    // `author` — the anon face is the API-declared `status.guestAvatarUrl`, with the
    // drawn mask only as the final fallback.
    private var isGuest: Bool { message.isAnonymous || message.author == nil }

    @ViewBuilder private var authorName: some View {
        if !isGuest, let author = message.author {
            NavigationLink(value: Route.profile(username: author.username)) {
                Text(author.name).font(.subheadline.weight(.semibold))
            }.buttonStyle(.plain)
        } else {
            Text(tr("guest.name")).font(.subheadline.weight(.semibold))
        }
    }

    var body: some View {
        let anonUrl = model.status?.guestAvatarUrl
        let avatar = Avatar(url: isGuest ? anonUrl : message.author?.avatarUrl,
                            name: isGuest ? OnvoConfig.Brand.guestName : (message.author?.name ?? OnvoConfig.Brand.guestName),
                            size: 34, isGuest: isGuest && anonUrl == nil)
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            // Tapping the avatar opens the profile too (not just the name).
            if !isGuest, let author = message.author {
                NavigationLink(value: Route.profile(username: author.username)) { avatar }.buttonStyle(.plain)
            } else {
                avatar
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    authorName
                    // onvo Plus: a pseudonymous id so Plus viewers can tell anonymous
                    // repliers apart (revealed server-side only when the viewer is Plus).
                    if case .revealed(let id?, _, _) = message.senderHint {
                        Text(id.hasPrefix("#") ? id : "#\(id)")
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    if !isGuest, let author = message.author {
                        Text("@\(author.username)").font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    // Timestamp pinned to the right: `Spacer` pushes it out, and
                    // `fixedSize()` + `layoutPriority(1)` keep it fully visible
                    // even when name/username truncate with an ellipsis.
                    Spacer(minLength: 4)
                    Text(RelativeTime.short(message.createdAt))
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize().layoutPriority(1)
                }
                if let body = message.body {
                    Text(body).font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
                if message.media != nil || message.mediaUrl != nil || (message.mediaType?.hasPrefix("image") ?? false) || (message.mediaType?.hasPrefix("video") ?? false) {
                    MediaEmbed(url: message.mediaUrl ?? "", type: message.mediaType, maxHeight: 200, media: message.media)
                }
                Button(action: onReply) {
                    Text(tr("post.reply")).font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).padding(.top, 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, indent)
    }
}

/// An optimistic reply: dimmed while sending, with an inline error + retry on
/// failure. Mirrors `ReplyRow` so it sits seamlessly in the list.
private struct PendingReplyRow: View {
    @Environment(AppModel.self) private var model
    let text: String
    let author: Status.User?
    var isAnonymous: Bool = false
    var depth: Int = 0
    let failed: Bool
    let onRetry: () -> Void
    let onCancel: () -> Void

    private var indent: CGFloat { CGFloat(min(depth, 5)) * 16 }
    private var name: String {
        isAnonymous ? tr("guest.name") : (author?.displayName ?? author?.username ?? "")
    }

    var body: some View {
        let anonUrl = model.status?.guestAvatarUrl
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Avatar(url: isAnonymous ? anonUrl : author?.avatarUrl, name: name, size: 34,
                   isGuest: isAnonymous && anonUrl == nil)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(name).font(.subheadline.weight(.semibold))
                    if !isAnonymous, let u = author?.username { Text("@\(u)").font(.caption).foregroundStyle(.secondary) }
                }
                Text(text).font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading).autoDirection(text)
                if failed {
                    HStack(spacing: OnvoSpacing.md) {
                        Label(tr("reply.failed"), systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        Button(tr("common.retry"), action: onRetry).fontWeight(.semibold)
                        Button(tr("common.cancel"), action: onCancel).foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                } else {
                    Text(tr("reply.sending")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, indent)
        .opacity(failed ? 1 : 0.45)
    }
}
