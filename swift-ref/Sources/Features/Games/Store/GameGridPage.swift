import SwiftUI

/// A page that ends in an endless grid of games, or in shelves: the Store, a genre, the library on iPad.
///
/// The genre row stays under the bar. `top` scrolls away above it and gets the measures.
struct GameGridPage<Top: View, Empty: View>: View {
    let model: GameListModel
    let section: String
    var showsGenres = true
    /// Shelves that take the place of the grid.
    var catalog: StoreModel.Catalog
    /// Scrolls up whenever it changes.
    var topSignal = 0
    let refresh: () async -> Void
    var clearSearch: () -> Void = {}
    @ViewBuilder let top: (StoreLayout) -> Top
    @ViewBuilder let empty: () -> Empty

    private enum Place: Hashable { case top, grid }

    private var taps = GameTaps()
    /// The grid has not scrolled under its header, so a new genre needs no scrolling.
    @State private var seesStart = true
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: GameListModel, section: String, showsGenres: Bool = true, catalog: StoreModel.Catalog = .grid, topSignal: Int = 0,
         refresh: @escaping () async -> Void, clearSearch: @escaping () -> Void = {},
         @ViewBuilder top: @escaping (StoreLayout) -> Top, @ViewBuilder empty: @escaping () -> Empty) {
        self.model = model
        self.section = section
        self.showsGenres = showsGenres
        self.catalog = catalog
        self.topSignal = topSignal
        self.refresh = refresh
        self.clearSearch = clearSearch
        self.top = top
        self.empty = empty
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = StoreLayout(width: geometry.size.width, hasLargeText: typeSize.isAccessibilitySize)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id(Place.top)
                        top(layout)
                        Color.clear.frame(height: 0).id(Place.grid)
                            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY >= -1 } action: { seesStart = $0 }
                        content(layout)
                    }
                    .padding(.bottom, OnvoSpacing.xl)
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshes { await refresh() }
                .onChange(of: topSignal) { withOnvoAnimation { reader.scrollTo(Place.top, anchor: .top) } }
                .onChange(of: model.query) { old, new in
                    if old.isFiltered != new.isFiltered || old.sort != new.sort || old.mode != new.mode {
                        reader.scrollTo(Place.top, anchor: .top)
                    } else if !seesStart {
                        reader.scrollTo(Place.grid, anchor: .top)
                    }
                }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .announcesResults(of: model)
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline { Task { await refresh() } }
        }
    }

    private func content(_ layout: StoreLayout) -> some View {
        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
            Section {
                Group {
                    switch catalog {
                    case .waiting: SkeletonGenreShelves(layout: layout)
                    case .shelves(let shelves): GenreShelfList(shelves: shelves, layout: layout)
                    case .grid: grid(layout)
                    }
                }
                // A shelf begins with its title, the grid with its covers.
                .padding(.top, catalog == .grid ? OnvoSpacing.sm : OnvoSpacing.lg)
                // What was chosen last, while the next games are on their way.
                .opacity(model.isChanging ? 0.45 : 1)
            } header: {
                if showsHeader { GenreBar(model: model, margin: layout.margin, showsGenres: showsGenres) }
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: model.isChanging)
    }

    private func grid(_ layout: StoreLayout) -> some View {
        let games = model.list.items.filter(taps.shows)
        let columns = Array(repeating: GridItem(.flexible(), spacing: StoreLayout.gutter, alignment: .top), count: layout.columns)
        let cover = CGSize(width: layout.cell, height: layout.cell / GameCard.Size.small.aspect)
        return VStack(spacing: 0) {
            LazyVGrid(columns: columns, spacing: StoreLayout.gutter) {
                ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                    GameCard(game: game, section: section)
                        .prefetchImages(covers(in: games, after: index, columns: layout.columns), size: cover)
                        .onAppear { model.list.loadMore(after: game) }
                }
            }
            GameListStatus(model: model, shown: games.count, clearSearch: clearSearch) {
                SkeletonGameGrid(columns: layout.columns)
            } empty: {
                empty()
            }
        }
        .padding(.horizontal, layout.margin)
    }

    /// The two rows that come next.
    private func covers(in games: [Game], after index: Int, columns: Int) -> [String?] {
        let start = min(index + columns, games.count)
        return games[start..<min(start + columns * 2, games.count)].map(\.cover)
    }

    /// With nothing to filter, the row of genres would only promise something.
    private var showsHeader: Bool {
        if model.query != model.base { return true }
        if case .failed = model.list.phase { return false }
        return !model.list.isEmpty
    }
}

extension View {
    /// Tells VoiceOver that a search or filter has an answer.
    func announcesResults(of model: GameListModel) -> some View {
        onChange(of: model.changes) {
            AccessibilityNotification.Announcement(tr("games.search.updated")).post()
        }
    }
}
