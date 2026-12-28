import SwiftUI

/// A post with its replies, and the field to answer.
struct ThreadDetailView: View {
    @State private var model: ThreadModel
    @State private var bar = ReplyBarModel()
    /// The reply that a link led to, tinted for a moment.
    @State private var tinted: String?
    @State private var hasReachedFocus = false
    @State private var isAtEnd = false
    @FocusState private var isWriting: Bool

    @Environment(AppModel.self) private var app
    @Environment(EngagementStore.self) private var engagement
    @Environment(\.postChanges) private var changes
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss

    init(postId: String, focusMessageId: String? = nil) {
        _model = State(initialValue: ThreadModel(postID: postId, focus: focusMessageId))
    }

    var body: some View {
        ScrollViewReader { scroll in
            content
                .refreshes { await model.refresh() }
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottom) { newReplies(scroll) }
                .safeAreaInset(edge: .bottom, spacing: 0) { bottom(scroll) }
                .onChange(of: model.showsFocus, initial: true) { reachFocus(scroll) }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("feed.thread.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let post = model.thread?.answer {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu { PostMenuItems(post: post) { answer(nil) } } label: { BarFace(.more) }
                        .tint(OnvoColor.text)
                        .accessibilityLabel(tr("post.menu"))
                }
            }
        }
        .composerReplacesTabs()
        .postDesk()
        .onAppear(perform: appear)
        .onDisappear {
            model.isOnScreen = false
            bar.keep(in: engagement.threads, for: model.postID)
        }
        .task(id: ObjectIdentifier(engagement)) {
            model.connect(api: app.api, engagement: engagement, changes: changes)
            await model.load()
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { Task { await model.refreshIfOld(isAtEnd: isAtEnd) } }
        }
        .onChange(of: model.isOver) { if model.isOver, model.isOnScreen { dismiss() } }
    }

    private func appear() {
        model.connect(api: app.api, engagement: engagement, changes: changes)
        let isBack = model.hasReplies
        model.isOnScreen = true
        if model.isOver { return dismiss() }
        bar.start(with: engagement.threads.draft(for: model.postID))
        if engagement.threads.startsReply == model.postID {
            engagement.threads.startsReply = nil
            bar.waitsForTarget = model.focus != nil
            // The keyboard comes up together with the page only after the push has ended.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                isWriting = true
            }
        }
        if isBack { Task { await model.refreshIfOld(isAtEnd: isAtEnd) } }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                OfflineBanner(tr("feed.thread.offline"))
                if let thread = model.thread {
                    ThreadPost(thread: thread) { answer(nil) }
                    ReplyList(model: model, tinted: tinted, isAtEnd: $isAtEnd, onReply: answer, onCancel: takeBack)
                } else {
                    placeholder
                }
            }
            .readableWidth()
            .padding(.bottom, OnvoSpacing.xl)
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        switch model.phase {
        case .loading, .loaded:
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                SkeletonPost(showsMedia: true).skeleton()
                ReplySkeletons()
            }
            .padding(OnvoSpacing.page)
        case .unavailable:
            EmptyState(art: .timeline, title: tr("notif.unavailable")).padding(.top, 80).frame(maxWidth: .infinity)
        case .failed(let isOffline):
            EmptyState(art: isOffline ? .offline : .broken,
                       title: tr(isOffline ? "toast.networkError" : "settings.account.actionError")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary) { await model.load() }
            }
            .padding(.top, 80)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Going to a reply

    /// Once per visit. Loading more later must not pull the reader back.
    private func reachFocus(_ scroll: ScrollViewProxy) {
        guard !hasReachedFocus, model.showsFocus, let focus = model.focus else { return }
        hasReachedFocus = true
        if bar.waitsForTarget {
            bar.waitsForTarget = false
            bar.target = model.reply(focus)
        }
        Task {
            // The rows have to exist before there is a place to scroll to.
            try? await Task.sleep(for: .milliseconds(80))
            withOnvoAnimation { scroll.scrollTo(focus, anchor: .center) }
            tinted = focus
            try? await Task.sleep(for: .seconds(2.2))
            tinted = nil
        }
    }

    @ViewBuilder
    private func newReplies(_ scroll: ScrollViewProxy) -> some View {
        ZStack {
            if let first = model.firstNew, !isAtEnd {
                OnvoButton(tr("feed.thread.newReplies"), icon: .arrowDown, kind: .glassAction, size: .small) {
                    withOnvoAnimation { scroll.scrollTo(first, anchor: .center) }
                    model.sawNew()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, OnvoSpacing.sm)
        .onvoAnimation(value: model.firstNew)
        .onChange(of: isAtEnd) { if isAtEnd { model.sawNew() } }
    }

    // MARK: Answering

    @ViewBuilder
    private func bottom(_ scroll: ScrollViewProxy) -> some View {
        if model.phase != .unavailable {
            if app.isMember {
                ReplyBar(bar: bar, isWriting: $isWriting, canSend: model.thread != nil && (model.hasReplies || !bar.waitsForTarget)) { send(scroll) }
            } else {
                GuestReplyBar()
            }
        }
    }

    private func answer(_ reply: Message?) {
        app.router.asMember(.post) {
            withOnvoAnimation(OnvoMotion.control) { bar.target = reply }
            isWriting = true
        }
    }

    private func send(_ scroll: ScrollViewProxy) {
        guard let post = model.thread?.answer, let user = app.status?.user else { return }
        let me = Author(id: user.id, username: user.username ?? "", displayName: user.displayName, avatarUrl: user.avatarUrl)
        guard let reply = bar.take(postID: model.postID, postMessage: post.id, author: me) else { return }
        Haptics.play(.tap)
        engagement.threads.keep(.init(), for: model.postID)
        engagement.threads.send(reply, changes: changes)
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withOnvoAnimation { scroll.scrollTo(reply.id.uuidString, anchor: .bottom) }
        }
    }

    /// The text of a reply that is not sent after all returns to the field.
    private func takeBack(_ reply: PendingReply) {
        withOnvoAnimation { engagement.threads.cancel(reply) }
        bar.put(back: reply, target: model.reply(reply.parentID))
        isWriting = true
    }
}

#if DEBUG
#Preview("Thread") {
    NavigationStack { ThreadDetailView(postId: "2") }.previewsPosts()
}
#endif
