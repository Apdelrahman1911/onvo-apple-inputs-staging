import SwiftUI

/// Opens `InteractionsSheet` with `.sheet(item:)`. The counts decide whether there is something
/// to switch between.
struct InteractionsRequest: Identifiable {
    enum Tab: String { case likes, reposts }

    let id = UUID()
    let messageId: String
    let initial: Tab
    let likeCount: Int
    let repostCount: Int
    /// Stories have likes only, at an address of their own.
    var isStory = false

    var hasReposts: Bool { !isStory && repostCount > 0 }
}

/// Who liked, reposted and quoted something. People the reader follows come first.
struct InteractionsSheet: View {
    private enum Tab: Hashable { case likes, reposts, quotes }

    let request: InteractionsRequest
    @State private var tab: Tab
    @State private var likes = LoadState<[Reaction]>.idle
    @State private var reposts = LoadState<[Reaction]>.idle
    @State private var opening: String?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private var people = PeopleActions()

    init(request: InteractionsRequest) {
        self.request = request
        // A list that is not there can not be the first one.
        let first: Tab = !request.hasReposts ? .likes : request.likeCount > 0 && request.initial == .likes ? .likes : .reposts
        _tab = State(initialValue: first)
    }

    /// The numbers come from the post. The lists can be shorter: they end at fifty and leave out people who
    /// hide their likes.
    private var tabs: [Choice<Tab>] {
        var tabs: [Choice<Tab>] = []
        if request.likeCount > 0 || !request.hasReposts { tabs.append(Choice(.likes, counted("post.likesLabel", request.likeCount))) }
        if request.hasReposts { tabs.append(Choice(.reposts, counted("post.repostsLabel", request.repostCount))) }
        let quotes = reposts.value?.filter { $0.quote != nil }.count ?? 0
        if quotes > 0 { tabs.append(Choice(.quotes, counted("feed.interactions.quotes", quotes))) }
        return tabs
    }

    private func counted(_ key: String, _ count: Int) -> String {
        count > 0 ? "\(tr(key)) · \(OnvoFormat.compact(count))" : tr(key)
    }

    var body: some View {
        let tabs = tabs
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        list.padding(.bottom, OnvoSpacing.xl)
                    } header: {
                        if tabs.count > 1 {
                            PlainTabs(selection: $tab, choices: tabs, arrangement: .equal)
                                .accessibilityLabel(tr("post.interactions"))
                                .background(OnvoColor.sheet)
                        }
                    }
                }
                .readableWidth()
            }
            .background(OnvoColor.sheet.ignoresSafeArea())
            .navigationTitle(tabs.count > 1 ? tr("post.interactions") : tabs[0].title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(onvo: .close) }
                        .tint(OnvoColor.text)
                        .accessibilityLabel(tr("common.close"))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onvoAnimation(OnvoMotion.fade, value: tabs.count)
        // Both at once: only the answer says whether there are quotes.
        .task { if request.likeCount > 0 || !request.hasReposts { await load(.likes) } }
        .task { if request.hasReposts { await load(.reposts) } }
    }

    // MARK: Rows

    @ViewBuilder
    private var list: some View {
        switch tab == .likes ? likes : reposts {
        case .idle, .loading:
            SkeletonList(6) { SkeletonRow(avatar: 44) }.padding(.horizontal, OnvoSpacing.page).padding(.top, OnvoSpacing.sm)
        case .failed(let error):
            ErrorState(error) { Task { await load(tab) } }
        case .loaded(let all):
            let rows = tab == .quotes ? all.filter { $0.quote != nil } : all
            if rows.isEmpty {
                EmptyState(icon: tab == .likes ? .heart : .repost, title: tr("feed.interactions.hidden"))
            } else if tab == .quotes {
                VStack(spacing: OnvoSpacing.sm) { ForEach(rows, content: quote) }
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.top, OnvoSpacing.sm)
            } else {
                groups(rows)
            }
        }
    }

    @ViewBuilder
    private func groups(_ rows: [Reaction]) -> some View {
        let known = rows.filter(\.isFollowed), others = rows.filter { !$0.isFollowed }
        let total = tab == .likes ? request.likeCount : request.repostCount
        VStack(alignment: .leading, spacing: 0) {
            if !known.isEmpty, !others.isEmpty { heading("feed.interactions.following") }
            ForEach(known, content: row)
            if !known.isEmpty, !others.isEmpty { heading("feed.interactions.others").padding(.top, OnvoSpacing.md) }
            ForEach(others, content: row)
            if total > rows.count {
                Text(tr("feed.interactions.more", ["count": OnvoFormat.compact(total - rows.count)]))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, OnvoSpacing.lg)
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }

    private func heading(_ key: String) -> some View {
        Text(tr(key))
            .onvoFont(.meta, weight: .semibold)
            .foregroundStyle(OnvoColor.textSecondary)
            .padding(.top, OnvoSpacing.sm)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ reaction: Reaction) -> some View {
        PersonRow(person: reaction.person, time: reaction.time, mark: tab == .likes ? .like : .repost,
                  onOpen: { leave(to: .profile(reaction.person)) }) { follow(reaction.person) }
            .personMenu(reaction.person) { dismiss() }
    }

    @ViewBuilder
    private func follow(_ person: Author) -> some View {
        // The sign-in can not open below this sheet. A guest finds the button on the profile.
        if model.isMember { FollowControl(person) }
    }

    /// What they said about it. A tap opens their post.
    private func quote(_ reaction: Reaction) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            PersonRow(person: reaction.person, time: reaction.time, onOpen: { leave(to: .profile(reaction.person)) }) { follow(reaction.person) }
            if let quote = reaction.quote {
                Button { open(quote, by: reaction.person) } label: {
                    HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                        let text = quote.body.flatMap { $0.isEmpty ? nil : $0 } ?? tr("feed.card.viewPost")
                        Text(verbatim: text)
                            .onvoFont(.callout)
                            .foregroundStyle(OnvoColor.text)
                            .lineLimit(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .autoDirection(text)
                        if opening == quote.id {
                            ProgressView().controlSize(.mini)
                        } else {
                            Icon(.chevronRight, size: 16).foregroundStyle(OnvoColor.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityHint(tr("feed.a11y.openThread"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, OnvoSpacing.xs)
        .padding(.bottom, 14)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }

    // MARK: Loading

    private func load(_ tab: Tab) async {
        switch tab {
        case .likes:
            guard likes.value == nil else { return }
            likes = .loading
            likes = await fetch {
                request.isStory
                    ? try await model.api.stories.likers(storyId: request.messageId).map { reaction($0.id, $0) }
                    : try await model.api.posts.likes(messageId: request.messageId).map { reaction($0.id, $0.user, $0.likedAt) }
            }
        case .reposts, .quotes:
            guard reposts.value == nil else { return }
            reposts = .loading
            reposts = await fetch {
                try await model.api.posts.reposts(messageId: request.messageId)
                    .map { reaction($0.id, $0.user, $0.repostedAt, quote: $0.quote) }
            }
        }
    }

    /// Whether the reader follows them is asked once, so that nobody moves away under a tap on Follow.
    private func reaction(_ id: String, _ person: Author, _ time: String? = nil, quote: Reposter.Quote? = nil) -> Reaction {
        Reaction(id: id, person: person, time: time, isFollowed: people.state(person) == .following, quote: quote)
    }

    /// Switching away in the middle leaves the list as if it was never asked for.
    private func fetch(_ rows: () async throws -> [Reaction]) async -> LoadState<[Reaction]> {
        do { return .loaded(try await rows()) } catch {
            return APIError.shown(error).map(LoadState.failed) ?? .idle
        }
    }

    // MARK: Leaving

    private func leave(to route: Route) {
        dismiss()
        model.router.open(route)
    }

    /// The list names the message of a quote but not its post, so that is looked up among the
    /// newest posts of its author. An older one is still on the profile.
    private func open(_ quote: Reposter.Quote, by person: Author) {
        guard opening == nil else { return }
        opening = quote.id
        Task {
            let posts = try? await model.api.posts.byUser(person.id, limit: 50).items
            opening = nil
            if let post = posts?.first(where: { $0.id == quote.id })?.postId {
                leave(to: .thread(postId: post))
            } else {
                leave(to: .profile(person))
            }
        }
    }
}

private struct Reaction: Identifiable {
    /// One person can be here for a repost and again for every quote.
    let id: String
    let person: Author
    let time: String?
    let isFollowed: Bool
    let quote: Reposter.Quote?
}
