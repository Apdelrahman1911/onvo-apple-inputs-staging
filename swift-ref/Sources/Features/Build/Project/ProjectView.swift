import SwiftUI

/// One game of the creator, built like its public page: the art with what one does most, and below it the places where
/// it can be played, its numbers and its versions.
struct ProjectView: View {
    let target: ProjectTarget
    @Environment(AppModel.self) private var app

    var body: some View {
        if app.isMember {
            ProjectScreen(target: target, model: ProjectModel(target.id, board: .of(app)))
        } else {
            EmptyState(art: .games, title: tr("studio.list.signedOut.title"), message: tr("studio.list.signedOut.body")) {
                OnvoButton(tr("studio.list.signedOut.action")) { app.router.asMember(.build) {} }
            }
        }
    }
}

private struct ProjectScreen: View {
    let target: ProjectTarget
    @State private var model: ProjectModel
    @State private var sheet: ProjectSheet?
    @State private var viewer: MediaViewerRequest?
    @State private var isTitleGone = false
    @State private var tab = ProjectTab.overview
    /// The link that was followed last. Another link to the same game counts again.
    @State private var arrived: ProjectTarget?
    @State private var isDiscarding = false
    @Namespace private var pictures

    @Environment(AppModel.self) private var app
    @Environment(PlayCenter.self) private var play
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    init(target: ProjectTarget, model: ProjectModel) {
        self.target = target
        _model = State(wrappedValue: model)
    }

    /// They start over when the game goes live, and not only half a minute later.
    private struct Numbers: Equatable {
        let isOn: Bool
        let live: Int?
        let hasLink: Bool
    }

    var body: some View {
        GeometryReader { screen in
            ScrollViewReader { reader in
                ScrollView {
                    content(width: screen.size.width, topInset: screen.safeAreaInsets.top)
                }
                .ignoresSafeArea(.container, edges: .top)
                .refreshes {
                    await model.reload()
                    await model.readNumbers()
                }
                .task(id: target) { await arrive(reader) }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(isTitleGone ? title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(isTitleGone || model.project == nil ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { if let project = model.project, !isMissing { menu(project).tint(OnvoColor.text) } }
        }
        .sheet(item: $sheet) { ProjectSheetContent(sheet: $0, model: model) { sheet = $0 } }
        .mediaViewer($viewer, from: pictures)
        .confirmationDialog(tr("studio.edit.discard.title"), isPresented: $isDiscarding, titleVisibility: .visible) {
            Button(tr("studio.edit.discard.confirm"), role: .destructive) { Task { await discard() } }
            Button(tr("studio.edit.discard.keep"), role: .cancel) {}
        } message: { Text(tr("studio.edit.discard.body")) }
        .modifier(ProjectZoom(id: target.id))
        .onAppear {
            model.onNotice = app.toasts.show
            model.untitled = StudioText.untitled
        }
        .task { await model.load() }
        // The sheet of the agent looks by itself. What happened there shows as soon as it is closed.
        .task(id: isWatching && sheet != .agent) { if isWatching, sheet != .agent { await model.watchAgents() } }
        .task(id: Numbers(isOn: isWatching, live: model.project?.live, hasLink: model.project?.link != nil)) {
            if isWatching { await model.watchNumbers() }
        }
        .onChange(of: sheet) { _, sheet in model.isInterrupted = sheet != nil }
        .onChange(of: model.conflict != nil, initial: true) { _, isThere in if isThere { sheet = .conflict } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { Task { await model.keep() } } }
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in if isOnline { Task { await model.reload() } } }
    }

    private var title: String { model.project.map(StudioText.title) ?? model.form.map(StudioText.title) ?? "" }
    /// Also when it was here a moment ago.
    private var isMissing: Bool {
        if case .missing = model.phase { return true }
        return false
    }
    private var isWatching: Bool { !isMissing && scenePhase == .active && play.stage != .fullScreen && NetworkStatus.shared.isOnline }
    private var desk: ProjectDesk { ProjectDesk(model: model, isOnline: NetworkStatus.shared.isOnline) { sheet = $0 } }

    // MARK: Content

    private enum Place: Hashable { case tabs }

    @ViewBuilder
    private func content(width: CGFloat, topInset: CGFloat) -> some View {
        if let project = model.project, !isMissing {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    let user = app.status?.user
                    GameArtHeader(game: Game(preview: project, creator: user?.username ?? "", creatorProfile: GameCreator(id: user?.id ?? "", displayName: user?.displayName, avatarUrl: user?.avatarUrl)),
                                  width: width, topInset: topInset) {
                        if !project.images.isEmpty { viewer = MediaViewerRequest(MediaItem.list(project.images)) }
                    }
                    .mediaViewerSource(project.images.first ?? "", in: pictures)
                    ProjectHead(desk: desk, project: project)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY + 70 < topInset } action: { isTitleGone = $0 }
                        .padding(.horizontal, OnvoSpacing.page)
                        .padding(.top, -GameArtHeader.overlap)
                        .frame(maxWidth: 720)
                }
                .padding(.bottom, OnvoSpacing.xl)
                .frame(width: width)
                .onArtColors(project.listing.cover, title: title)
                VStack(spacing: OnvoSpacing.lg) {
                    PlainTabs(selection: $tab, choices: ProjectTab.allCases.map { Choice($0, tr("studio.tab.\($0.rawValue)")) }, arrangement: .equal)
                        .id(Place.tabs)
                    VStack(spacing: OnvoSpacing.section) {
                        OfflineBanner(tr("studio.project.offline")).padding(.horizontal, -OnvoSpacing.page)
                        if model.hasEdits { kept }
                        switch tab {
                        case .overview: ProjectOverview(desk: desk, project: project)
                        case .analytics: ProjectAnalytics(project: project)
                        case .versions: BuildsSection(desk: desk, project: project)
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.page)
                }
                .padding(.top, 6)
                .padding(.bottom, OnvoSpacing.section)
                .frame(maxWidth: 720)
                .frame(width: width)
                .frame(minHeight: 420, alignment: .top)
                .pageOverArt()
            }
            .frame(width: width)
        } else {
            waiting(width: width, topInset: topInset)
        }
    }

    /// Edits of an earlier visit, or of a save that did not work.
    private var kept: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            Hint(tr(model.isRestored ? "studio.edit.restored" : "studio.card.unsaved"), icon: .pencil, tone: .warning)
            FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
                OnvoButton(tr("studio.edit.save"), kind: .inverse, size: .small, isLoading: model.work == .saving) { Task { await save() } }
                    .disabled(!desk.canWrite)
                OnvoButton(tr("studio.edit.discard.confirm"), kind: .plain, size: .small) { isDiscarding = true }
                    .disabled(model.work != nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface(radius: OnvoRadius.xxl)
    }

    // MARK: Before there is a project

    @ViewBuilder
    private func waiting(width: CGFloat, topInset: CGFloat) -> some View {
        let height = GameArtHeader.height(width: width, topInset: topInset)
        switch model.phase {
        case .loading, .ready:
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                SkeletonBox(radius: 0).frame(height: height)
                Group {
                    SkeletonLine(width: 90, height: 22)
                    SkeletonLine(width: 210, height: 26)
                    SkeletonBox(radius: OnvoRadius.xxl).frame(height: 52)
                    SkeletonBox(radius: OnvoRadius.card).frame(height: 170)
                }
                .padding(.horizontal, OnvoSpacing.page)
            }
            .skeleton()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("studio.project.loading"))
        case .missing:
            EmptyState(art: .broken, title: tr("studio.error.missing")) {
                OnvoButton(tr("studio.project.back"), kind: .secondary) {
                    if !app.router.clear(.project(target)) { dismiss() }
                }
            }
            .padding(.top, topInset + OnvoSpacing.xxl)
        case .failed(let error):
            EmptyState(icon: error.isOffline ? .offline : .alert, title: tr("studio.project.failed"),
                       message: ProjectFailure(error).map { tr($0.key) }) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: { await model.load() })
            }
            .padding(.top, topInset + OnvoSpacing.xxl)
        }
    }

    // MARK: Actions

    private func menu(_ project: Project) -> some View {
        Menu {
            if let open = project.sharedID {
                Button { app.router.open(.game(GameTarget(id: open))) } label: { Label(tr("studio.project.openPage"), onvo: .arrowUpRight) }
            }
            Button {
                UIPasteboard.general.string = project.id
                app.toasts.success(tr("studio.link.copied"))
            } label: { Label(tr("studio.project.copyId"), onvo: .copy) }
            Button { Task { await model.refreshVersions() } } label: { Label(tr("studio.project.refresh"), onvo: .refresh) }
            if project.live != nil {
                Section { DangerButton(tr("studio.store.remove"), onvo: .store) { sheet = .release(.unpublish) } }
            }
        } label: { Icon(.more) }
            .accessibilityLabel(tr("studio.project.more"))
    }

    private func save() async {
        if let failure = await model.save(), failure != .conflict { app.toasts.error(tr(failure.key)) }
    }

    private func discard() async {
        await model.discard()
    }

    /// Does once what the link asked for.
    private func arrive(_ reader: ScrollViewProxy) async {
        guard arrived != target else { return }
        guard target.section != nil || target.version != nil else { return }
        for _ in 0..<150 where model.project == nil && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled, let project = model.project else { return }
        arrived = target
        if let version = target.version, (1...max(project.latest, 1)).contains(version) { return sheet = .version(version) }
        tab = target.section == .builds ? .versions : .overview
        withOnvoAnimation { reader.scrollTo(Place.tabs, anchor: .center) }
        if target.section == .review { sheet = .publish }
        if target.section == .artwork { sheet = .artwork }
    }
}

/// The parts of the page of an own game.
enum ProjectTab: String, CaseIterable, Hashable { case overview, analytics, versions }

#if DEBUG
#Preview("Project") {
    NavigationStack { ProjectScreen(target: ProjectTarget(id: "night-shift"), model: ProjectSamples.model) }.previewsApp()
}
#Preview("Arabic, large") {
    NavigationStack { ProjectScreen(target: ProjectTarget(id: "night-shift"), model: ProjectSamples.model) }
        .previewsApp()
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
