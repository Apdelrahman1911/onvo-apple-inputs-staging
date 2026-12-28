import SwiftUI

/// "My games": everything a creator is working on, the last game first.
struct ProjectsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        page.navigationTitle(tr("studio.list.title")).navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var page: some View {
        if app.isMember {
            ProjectList(board: .of(app)).id(app.session.id)
        } else {
            ScrollView {
                EmptyState(art: .games, title: tr("studio.list.signedOut.title"), message: tr("studio.list.signedOut.body")) {
                    OnvoButton(tr("studio.list.signedOut.action")) { app.router.asMember(.build) {} }
                }
                .containerRelativeFrame(.vertical)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct ProjectList: View {
    let board: ProjectBoard
    @State private var search = ""
    @State private var isCreating = false
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: OnvoSpacing.lg) {
                    OfflineBanner(tr("studio.list.offline"))
                    if !board.projects.isEmpty {
                        ChipBar(selection: $router.projectFilter, choices: choices, label: tr("studio.list.filter"))
                        if !inFilter.isEmpty {
                            SearchField(text: $search, prompt: tr("studio.list.search")).padding(.horizontal, OnvoSpacing.page)
                        }
                    }
                    content.padding(.horizontal, OnvoSpacing.page)
                }
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.section)
                .frame(maxWidth: OnvoSize.wide)
                .frame(maxWidth: .infinity)
                .id(Top.top)
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshes { await board.refresh() }
            .onChange(of: router.stacks[.build]?.retaps) {
                withOnvoAnimation { reader.scrollTo(Top.top, anchor: .top) }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .toolbar {
            if !board.projects.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isCreating = true } label: { Icon(.plus) }.accessibilityLabel(tr("studio.list.new"))
                        .tint(OnvoColor.text)
                }
            }
        }
        .sheet(isPresented: $isCreating) { NewGameSheet() }
        .onvoAnimation(value: router.projectFilter)
        .task { await board.load() }
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in if isOnline { Task { await board.refresh() } } }
        .onChange(of: board.refreshError == nil) { _, isFine in
            if !isFine, NetworkStatus.shared.isOnline { app.toasts.error(tr("studio.list.failed")) }
        }
    }

    private enum Top { case top }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch board.phase {
        case .idle, .loading: skeleton
        case .failed(let error):
            EmptyState(icon: error.isOffline ? .offline : .alert,
                       title: tr(error.isOffline ? "studio.list.offline.empty" : "studio.list.failed")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: { await board.refresh() })
            }
            .padding(.top, OnvoSpacing.xxl)
        case .loaded: loaded
        }
    }

    @ViewBuilder
    private var loaded: some View {
        let games = found
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            if !games.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: StoreLayout.gutter, alignment: .top)], spacing: StoreLayout.gutter) {
                    ForEach(games) { game in card(game) { ProjectPoster(project: game, hasEdits: board.edits[game.id] != nil) } }
                }
                builder
            } else if !inFilter.isEmpty {
                EmptyState(icon: .search, title: tr("studio.empty.search.title"), message: tr("studio.empty.search.body")) {
                    OnvoButton(tr("studio.empty.search.clear"), kind: .secondary) { search = "" }
                }
            } else {
                @Bindable var router = router
                ProjectsEmpty(board: board, filter: $router.projectFilter) { isCreating = true }
                    .frame(maxWidth: .infinity)
                    .padding(.top, OnvoSpacing.lg)
                builder
            }
        }
    }

    private func card(_ project: Project, @ViewBuilder label: () -> some View) -> some View {
        let isOpen = router.splits(.build) && router.stacks[.build]!.detail.first?.page == .project(ProjectTarget(id: project.id))
        return Button { router.show(.project(ProjectTarget(id: project.id))) } label: { label() }
            .buttonStyle(PressableButtonStyle(scale: 0.98))
            .background(isOpen ? OnvoColor.fill : .clear, in: RoundedRectangle.onvo(OnvoRadius.xxl).inset(by: -OnvoSpacing.sm))
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            .contextMenu { ProjectMenu(project: project) }
    }

    private var builder: some View {
        Button { router.open(nil, in: .build) } label: {
            OnvoRow(tr("studio.list.builder.title"), detail: tr("studio.list.builder.body"), icon: .hammer, accessory: .chevron)
                .padding(.vertical, 6)
                .cardSurface()
        }
        .buttonStyle(PressableButtonStyle(scale: 0.98))
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(16 / 9, contentMode: .fit)
            SkeletonLine(width: 180, height: 18)
            SkeletonLine(width: 130)
            HStack(spacing: OnvoSpacing.md) {
                SkeletonBox(radius: OnvoRadius.lg).frame(width: 128, height: 72)
                VStack(alignment: .leading, spacing: 9) {
                    SkeletonLine(width: 130)
                    SkeletonLine(width: 80)
                }
            }
            .padding(.top, OnvoSpacing.md)
        }
        .frame(maxWidth: 520, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .skeleton()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("studio.list.loading"))
    }

    // MARK: Filters

    private var inFilter: [Project] {
        let filter = router.projectFilter
        return filter == .all ? board.projects : board.projects.filter { $0.place == filter }
    }

    private var found: [Project] { inFilter.filter { $0.matches(search) } }

    /// Counts appear when every page is here. Before that they would only be a part.
    private var choices: [Choice<AppLink.ProjectFilter>] {
        func count(_ filter: AppLink.ProjectFilter) -> Int {
            guard board.isComplete else { return 0 }
            return filter == .all ? board.projects.count : board.projects.filter { $0.place == filter }.count
        }
        return [Choice(.all, tr("studio.list.filter.all"), count: count(.all)),
                Choice(.drafts, tr("studio.list.filter.drafts"), count: count(.drafts)),
                Choice(.live, tr("studio.list.filter.link"), count: count(.live)),
                Choice(.published, tr("studio.list.filter.store"), count: count(.published))]
    }
}

/// What a long press on a game offers.
private struct ProjectMenu: View {
    let project: Project
    @Environment(AppModel.self) private var app

    var body: some View {
        if project.latest > 0 {
            Button { Task { await ProjectPlayer(app: app).playNewest(of: project) } } label: {
                Label(tr("studio.project.preview"), onvo: .play)
            }
        }
        if let link = project.link {
            let url = GamePlayAddress.url(link.id)
            Button {
                UIPasteboard.general.string = url.absoluteString
                app.toasts.success(tr("studio.link.copied"))
            } label: { Label(tr("studio.link.copy"), onvo: .copy) }
            ShareLink(item: url) { Label(tr("studio.link.share"), onvo: .share) }
        }
        if project.live != nil {
            Button { app.router.open(.game(GameTarget(id: project.id))) } label: { Label(tr("studio.store.view"), onvo: .store) }
        }
        Button { app.router.show(.project(ProjectTarget(id: project.id))) } label: {
            Label(tr("studio.build.manage"), onvo: .sliders)
        }
    }
}

#if DEBUG
#Preview("My games") {
    NavigationStack { ProjectList(board: ProjectSamples.board) }.previewsApp()
}
#Preview("Arabic, large") {
    NavigationStack { ProjectList(board: ProjectSamples.board) }
        .previewsApp()
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
