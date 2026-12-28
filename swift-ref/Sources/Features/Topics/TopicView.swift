import SwiftUI

/// The newest posts about one topic. The chips change the page in place, so the way back stays
/// one step long.
struct CategoryFeedView: View {
    /// Nil for an address that names no topic of ours.
    @State private var topic: Category?
    @State private var posts: PostListModel
    private let first: Category?
    /// The posts on screen are still those of the topic before.
    @State private var isChanging = false

    init(slug: String) {
        let topic = Category(rawValue: slug.lowercased())
        first = topic
        _topic = State(initialValue: topic)
        _posts = State(initialValue: PostListModel(.topic) { api in
            guard let topic else { return PageSource { _ in ListPage(items: []) } }
            return api.feed.categorySource(topic.rawValue)
        })
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        if let topic {
                            PostList(model: posts) { EmptyState(icon: topic.icon, title: tr("discover.empty")) }
                                .padding(.top, OnvoSpacing.sm)
                                .opacity(isChanging ? 0.4 : 1)
                                .allowsHitTesting(!isChanging)
                                .onvoAnimation(OnvoMotion.fade, value: isChanging)
                        } else {
                            EmptyState(art: .search, title: tr("discover.empty"))
                        }
                    } header: {
                        ChipBar(selection: $topic, choices: topics.map { Choice($0, $0.title, icon: $0.icon) },
                                label: tr("discover.topics"))
                            .pinnedHeader()
                    }
                }
                .readableWidth()
                // Not the posts themselves: they would end up behind the chips.
                .id(Self.top)
            }
            .refreshes { if topic != nil { await posts.refresh() } }
            .onChange(of: topic) { _, next in
                guard let next else { return }
                // A new list is read from its beginning.
                reader.scrollTo(Self.top, anchor: .top)
                isChanging = true
                Task {
                    await posts.change { $0.feed.categorySource(next.rawValue) }
                    // A slower answer to an earlier tap says nothing about this one.
                    if topic == next { isChanging = false }
                }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(topic?.title ?? tr("discover.title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private static let top = "top"

    /// The seven of the app. A link can lead to one of the others, which then comes first.
    private var topics: [Category] {
        guard let first, !Category.featured.contains(first) else { return Category.featured }
        return [first] + Category.featured
    }
}

/// The topics as tiles, for the search page before anything is typed.
struct TopicTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 156), spacing: OnvoSpacing.sm)],
                  spacing: OnvoSpacing.sm) {
            ForEach(Category.featured) { topic in
                NavigationLink(value: Route.category(slug: topic.rawValue)) {
                    HStack(spacing: OnvoSpacing.sm) {
                        Icon(topic.icon, filled: true, size: 22).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
                        Text(topic.title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                            .multilineTextAlignment(.leading).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 60)
                    .cardSurface()
                }
                .buttonStyle(.pressable)
            }
        }
    }
}

#if DEBUG
#Preview("Topic") {
    let model = AppModel()
    NavigationStack { CategoryFeedView(slug: "gaming") }
        .environment(model).environment(model.router).session(model.session)
}
#endif
