import SwiftUI

/// A shelf as rows, with the system's swipe to remove a saved game.
struct LibraryList<Top: View, Empty: View>: View {
    let model: GameListModel
    let topSignal: Int
    @ViewBuilder let top: () -> Top
    @ViewBuilder let empty: () -> Empty

    private var taps = GameTaps()

    init(model: GameListModel, topSignal: Int, @ViewBuilder top: @escaping () -> Top, @ViewBuilder empty: @escaping () -> Empty) {
        self.model = model
        self.topSignal = topSignal
        self.top = top
        self.empty = empty
    }

    var body: some View {
        let games = model.list.items.filter(taps.shows)
        ScrollViewReader { reader in
            List {
                top().shelfRow().id("top")
                Section {
                    ForEach(games) { game in
                        GameRow(game: game, section: "library-\(model.origin)")
                            .padding(.horizontal, OnvoSpacing.page)
                            .opacity(model.isChanging ? 0.45 : 1)
                            .shelfRow()
                            .swipeActions(edge: .trailing) { removal(of: game) }
                            .onAppear { model.list.loadMore(after: game) }
                    }
                    GameListStatus(model: model, shown: games.count, clearSearch: {}) {
                        SkeletonList(6, spacing: OnvoSpacing.lg) { SkeletonGameRow() }.padding(.vertical, OnvoSpacing.sm)
                    } empty: {
                        empty()
                    }
                    .shelfRow()
                    if model.origin == .saved {
                        SavedPostsLink()
                            .padding(.horizontal, OnvoSpacing.page)
                            .padding(.vertical, OnvoSpacing.lg)
                            .shelfRow()
                    }
                } header: {
                    if showsFilters {
                        GenreBar(model: model, margin: OnvoSpacing.page)
                            .textCase(nil)
                            .listRowInsets(EdgeInsets())
                    }
                }
                .listSectionSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .refreshes { await model.refresh() }
            .onChange(of: topSignal) { withOnvoAnimation { reader.scrollTo("top", anchor: .top) } }
        }
        .announcesResults(of: model)
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline { Task { await model.refresh() } }
        }
    }

    /// An empty shelf has nothing to filter.
    private var showsFilters: Bool { model.query != model.base || !model.list.items.isEmpty }

    @ViewBuilder
    private func removal(of game: Game) -> some View {
        if model.origin == .saved {
            // Without the destructive role, which takes the row away before the model does.
            Button { taps.setSaved(false, game) } label: {
                Label(tr("games.unsave"), onvo: .bookmark, filled: true)
            }
            .tint(OnvoColor.danger)
        }
    }
}

/// Leads to the saved posts, because people look for everything they saved in one place.
struct SavedPostsLink: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.open(Route.bookmarks) } label: {
            OnvoRow(tr("games.library.posts"), icon: .comment, accessory: .chevron)
        }
        .buttonStyle(.row)
        .cardSurface(radius: OnvoRadius.xl)
    }
}

private extension View {
    /// A row of a list without anything the system adds.
    func shelfRow() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(OnvoColor.canvas)
    }
}
