import SwiftUI

/// Who saw and who liked the own story.
struct StoryActivitySheet: View {
    let storyID: String
    let share: () -> Void
    @State private var list: StoryActivityModel.List
    @State private var model: StoryActivityModel
    @Environment(StoryTray.self) private var tray
    @Environment(LiveUpdates.self) private var live

    init(storyID: String, list: StoryActivityModel.List, share: @escaping () -> Void, model: @autoclosure @escaping () -> StoryActivityModel) {
        self.storyID = storyID
        self.share = share
        _list = State(initialValue: list)
        _model = State(wrappedValue: model())
    }

    private var story: Story? { tray.story(storyID) }
    /// Somebody may have looked since the story was loaded. The number is never smaller than the list.
    private func count(_ list: StoryActivityModel.List) -> Int {
        max((list == .viewers ? story?.views : story?.likes) ?? 0, model[list].value?.count ?? 0)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SheetHeader(tr("stories.activity.title"), subtitle: endsIn)
                PlainTabs(selection: $list, choices: [
                    Choice(.viewers, tr("stories.viewers"), icon: .eye, count: count(.viewers)),
                    Choice(.likes, tr("stories.likes"), icon: .heart, count: count(.likes)),
                ], arrangement: .equal)
                .accessibilityLabel(tr("stories.activity.title"))
                ScrollView { rows.padding(.horizontal, OnvoSpacing.page).padding(.bottom, OnvoSpacing.xl) }
            }
            .readableWidth()
            .background(OnvoColor.sheet.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onvoDestinations()
        }
        .presentationDetents([.medium, .large])
        .task(id: list) { await model.load(list) }
        .task { await follow() }
    }

    private var endsIn: String? {
        guard let end = story?.expiresAt, end > .now else { return nil }
        return tr("stories.viewer.endsIn", ["time": StoryTime.left(until: end)])
    }

    @ViewBuilder
    private var rows: some View {
        switch model[list] {
        case .idle, .loading:
            SkeletonList(6) { SkeletonRow() }.skeleton()
        case .failed:
            ErrorState(message: tr(list == .viewers ? "stories.activity.viewersError" : "stories.activity.likesError")) {
                Task { await model.load(list) }
            }
        case .loaded(let people):
            LazyVStack(alignment: .leading, spacing: 0) {
                if model.hidesSomebody(list, count: count(list)) {
                    InfoNote(tr("stories.activity.privateNote"), icon: .lock).padding(.vertical, OnvoSpacing.sm)
                }
                if people.isEmpty, count(list) == 0 { empty }
                ForEach(people) { person in StoryViewerRow(viewer: person, showsLike: list == .viewers) }
                if model.isCut(list) {
                    Text(tr("stories.activity.latest", ["count": list.most]))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, OnvoSpacing.lg)
                }
            }
        }
    }

    private var empty: some View {
        EmptyState(icon: list == .viewers ? .eye : .heart, title: tr(list == .viewers ? "stories.noViewers" : "stories.noLikes"),
                   message: tr("stories.activity.emptyHint")) {
            OnvoButton(tr("stories.viewer.share"), icon: .share, action: share)
        }
        .padding(.top, OnvoSpacing.xl)
    }

    /// Somebody looks or likes: the server says that there is news, not what. A popular story
    /// brings more of it than anybody can read, so one look every five seconds is enough.
    private func follow() async {
        for await _ in live.changes(of: .notifications) {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            await model.load(list, quietly: true)
        }
    }
}

private struct StoryViewerRow: View {
    let viewer: StoryViewer
    let showsLike: Bool

    var body: some View {
        if let user = viewer.user {
            PersonRow(person: user) { trailing }
        } else {
            HStack(spacing: OnvoSpacing.md) {
                GuestAvatar(size: 44)
                Text(verbatim: Author.guest.name).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                Spacer(minLength: 0)
                trailing
            }
            .frame(minHeight: 60)
        }
    }

    private var trailing: some View {
        HStack(spacing: OnvoSpacing.sm) {
            if let date = RelativeTime.date(from: viewer.viewedAt) {
                Text(verbatim: OnvoFormat.relative(date))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .accessibilityLabel(OnvoFormat.spoken(date))
            }
            if showsLike, viewer.liked {
                Icon(.heart, filled: true, size: 18, label: tr("stories.activity.a11y.liked")).foregroundStyle(OnvoColor.heart)
            }
        }
    }
}

#if DEBUG
#Preview("Activity") {
    let app = AppModel()
    StoryActivitySheet(storyID: "1", list: .viewers, share: {}, model: StoryActivityModel(storyID: "1", api: app.api, requests: StoryRequests()))
        .environment(StorySamples.tray(app.api))
        .roomPreviewSetting()
}
#endif
