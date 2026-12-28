import SwiftUI

/// The shop window of ONVO: what is new, what is best, where people play right now, and then every game there is.
struct StoreView: View {
    let model: StoreModel
    /// In front of the person, not under a page, the player or another section.
    let isVisible: Bool
    let topSignal: Int

    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    private var taps = GameTaps()

    init(model: StoreModel, isVisible: Bool, topSignal: Int = 0) {
        self.model = model
        self.isVisible = isVisible
        self.topSignal = topSignal
    }

    var body: some View {
        GameGridPage(model: model.grid, section: "store", catalog: model.catalog(where: taps.shows), topSignal: topSignal, refresh: refresh) { layout in
            top(layout)
        } empty: {
            EmptyState(art: .games, title: tr("games.empty.title"), message: tr("games.empty.body")) {
                OnvoButton(tr("games.empty.action"), icon: .hammer) { app.router.open(AppLink.build) }
            }
        }
        .task(id: isVisible) {
            guard isVisible else { return }
            // Not one after the other: the Store must not wait for the list of blocked people.
            async let blocked: Void = loadBlocked()
            await model.open()
            await blocked
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled, NetworkStatus.shared.isOnline { await model.update() }
            }
        }
        // A guest signed in: bookmarks are known now.
        .onChange(of: app.session.id) { Task { await refresh() } }
    }

    private var nextCovers: [String?] { (model.genres.shelves ?? []).flatMap { $0.items.prefix(6).map(\.cover) } }

    private func refresh() async {
        async let blocked: Void = loadBlocked()
        await model.refresh()
        await blocked
    }

    private func loadBlocked() async {
        if app.isMember { await app.session.games.loadBlocked() }
    }

    private func top(_ layout: StoreLayout) -> some View {
        ShelfStack {
            if !model.grid.list.items.isEmpty { OfflineBanner(tr("games.offline.saved")) }
            if model.showsShelves { shelves(layout) }
        }
        // The first screen of every genre, so that it is complete with the tap.
        .prefetchImages(nextCovers, size: CGSize(width: layout.cell, height: layout.cell / GameCard.Size.small.aspect))
        .task(id: nextCovers, priority: .utility) {
            await MeltedColors.prepare(nextCovers, aspect: GameCard.Size.small.aspect, start: GameCard.Size.small.melt)
        }
        .padding(.top, OnvoSpacing.sm)
        .padding(.bottom, model.showsShelves ? OnvoSpacing.shelf - OnvoSpacing.xs : OnvoSpacing.sm)
    }

    @ViewBuilder
    private func shelves(_ layout: StoreLayout) -> some View {
        let featured = model.featured(where: taps.shows)
        let rated = model.topRated(where: taps.shows)
        if !featured.isEmpty {
            FeaturedPager(games: featured, layout: layout).padding(.top, -OnvoSpacing.xs)
        } else if isLoading {
            StoreSkeleton(layout: layout).padding(.top, -OnvoSpacing.xs)
        }
        if !rated.isEmpty {
            TopRatedRail(games: rated, layout: layout) {
                Task {
                    await model.grid.change {
                        $0 = GameQuery()
                        $0.sort = .rating
                    }
                }
            }
        }
        RoomRail(game: nil, margin: layout.margin)
            // It asks for news while the scene is active. Behind another section it need not.
            .environment(\.scenePhase, isVisible ? scenePhase : .inactive)
    }

    private var isLoading: Bool {
        switch model.grid.list.phase {
        case .idle, .loading: true
        case .loaded, .failed: false
        }
    }
}

/// The poster and the ranking before anything is known.
private struct StoreSkeleton: View {
    let layout: StoreLayout

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.shelf) {
            SkeletonBox(radius: OnvoRadius.card)
                .aspectRatio(layout.isWide ? 16 / 9 : 4 / 5, contentMode: .fit)
                .frame(width: layout.hero)
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                SkeletonLine(width: 130, height: 18)
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: OnvoSpacing.md) {
                        SkeletonBox(radius: OnvoRadius.lg).frame(width: 60, height: 60)
                        VStack(alignment: .leading, spacing: 9) {
                            SkeletonLine(width: 120)
                            SkeletonLine(width: 84, height: 10)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, layout.margin)
        .skeleton()
    }
}

#if DEBUG
#Preview("Store") {
    NavigationStack { StoreView(model: .sample(), isVisible: true) }.gamePreviewSetting()
}

#Preview("Loading") {
    StoreView(model: .sample(GameSamples.waiting), isVisible: true).gamePreviewSetting()
}

#Preview("Nothing published") {
    StoreView(model: .sample(GameSamples.source([])), isVisible: true).gamePreviewSetting()
}

#Preview("Failed, Arabic, large text") {
    StoreView(model: .sample(GameSamples.failing(APIError(httpStatus: 500, rawCode: "server_error", message: ""))), isVisible: true)
        .gamePreviewSetting()
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.accessibility3)
}

extension View {
    @MainActor
    func gamePreviewSetting() -> some View {
        let model = AppModel()
        return environment(model).environment(model.router).environment(model.play).environment(model.toasts)
            .session(model.session)
            .background(OnvoColor.canvas)
    }
}
#endif
