import SwiftUI

/// The comments below a story, with one level of answers, and the field to add one.
struct StoryCommentsSheet: View {
    let story: Story
    let asMember: (@escaping () -> Void) -> Void
    @State private var model: StoryCommentsModel
    @State private var reporting: Author?
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(Relationships.self) private var people

    init(story: Story, asMember: @escaping (@escaping () -> Void) -> Void, model: @autoclosure @escaping () -> StoryCommentsModel) {
        self.story = story
        self.asMember = asMember
        _model = State(wrappedValue: model())
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SheetHeader(tr("stories.comments"), subtitle: model.count > 0 ? tr("stories.commentsCount", count: model.count) : nil)
                ScrollViewReader { reader in
                    ScrollView {
                        list.padding(.horizontal, OnvoSpacing.page).padding(.bottom, OnvoSpacing.xl).readableWidth()
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: model.pending.last?.id) { _, id in
                        if let id { withOnvoAnimation { reader.scrollTo(id, anchor: .bottom) } }
                    }
                }
                StoryCommentBar(model: model, isWriting: $isWriting, asMember: asMember)
            }
            .background(OnvoColor.sheet.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onvoDestinations()
        }
        .presentationDetents([.medium, .large])
        .task { await follow() }
        .sheet(item: $reporting) { ReportSheet(target: ReportTarget(kind: .user, id: $0.id)) }
    }

    @ViewBuilder
    private var list: some View {
        switch model.comments {
        case .idle, .loading:
            SkeletonList(4) { SkeletonRow() }.skeleton()
        case .failed:
            // Never the words for an empty list: there may be many.
            ErrorState(message: tr(model.isClosed ? "stories.comments.ended" : "stories.comments.loadError"),
                       retry: model.isClosed ? nil : { Task { await model.load() } })
        case .loaded(let comments):
            let shown = comments.filter { !people.blocked.contains($0.author.id) }
            if shown.isEmpty, model.pending.isEmpty {
                EmptyState(icon: .comment, title: tr("stories.noComments")).padding(.top, OnvoSpacing.xl)
            } else {
                LazyVStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                    ForEach(shown) { comment in thread(comment) }
                    ForEach(model.pending(below: nil)) { pending($0) }
                }
                .onvoAnimation(OnvoMotion.layout, value: model.pending.map(\.id))
            }
        }
    }

    private func thread(_ comment: StoryComment) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            row(comment, answers: true)
            let replies = comment.replies.filter { !people.blocked.contains($0.author.id) }
            let waiting = model.pending(below: comment.id)
            if !replies.isEmpty || !waiting.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    // The server knows one level only, so an answer offers no answer.
                    ForEach(replies) { row($0, answers: false) }
                    ForEach(waiting) { pending($0) }
                }
                .padding(.leading, OnvoSpacing.xl)
                .overlay(alignment: .leading) {
                    Capsule().fill(OnvoColor.hairline).frame(width: 2).padding(.leading, 17).padding(.vertical, 6)
                }
            }
        }
    }

    private func row(_ comment: StoryComment, answers: Bool) -> some View {
        StoryCommentRow(comment: comment, isStoryOwner: comment.author.id == story.user.id && !comment.isAnonymous,
                        canReport: comment.author.id != app.status?.user.id,
                        reply: answers && !model.isClosed ? { answer(comment) } : nil,
                        like: { like(comment) }, report: { asMember { reporting = comment.author } })
    }

    private func pending(_ comment: PendingComment) -> some View {
        PendingCommentRow(comment: comment, isClosed: model.isClosed, retry: { model.retry(comment) }, discard: { model.discard(comment) })
            .id(comment.id)
    }

    private func answer(_ comment: StoryComment) {
        asMember {
            model.target = comment
            isWriting = true
        }
    }

    private func like(_ comment: StoryComment) {
        asMember {
            Haptics.play(.tap)
            model.setLiked(!comment.liked, comment) { [toasts = app.toasts] _ in toasts.error(tr("stories.like.error")) }
        }
    }

    /// Comments have no live updates, so an open sheet looks now and then.
    private func follow() async {
        await model.load()
        while (try? await Task.sleep(for: .seconds(15))) != nil {
            guard UIApplication.shared.applicationState == .active, !model.isClosed else { continue }
            await model.load(quietly: true)
        }
    }
}

#if DEBUG
#Preview("Comments") {
    let app = AppModel()
    StoryCommentsSheet(story: StorySamples.stories[0], asMember: { $0() }, model: StoryCommentsModel(
        storyID: "1", me: nil, api: app.api, requests: StoryRequests()))
        .roomPreviewSetting()
}
#endif
