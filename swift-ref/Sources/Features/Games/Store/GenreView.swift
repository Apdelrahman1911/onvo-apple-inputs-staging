import SwiftUI

/// All games of one genre, from a link or a game page.
struct GenreView: View {
    let category: GameCategory
    @Environment(AppModel.self) private var app

    var body: some View { GenrePage(category: category, model: GameListModel(.store, base: GameQuery(category: category), api: app.api)) }
}

private struct GenrePage: View {
    let category: GameCategory
    @State private var model: GameListModel
    @State private var isOnScreen = false
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    init(category: GameCategory, model: @autoclosure () -> GameListModel) {
        self.category = category
        _model = State(initialValue: model())
    }

    private var isVisible: Bool { isOnScreen && scenePhase == .active && app.play.stage != .fullScreen }

    var body: some View {
        GameGridPage(model: model, section: "genre-\(category.rawValue)", showsGenres: false) {
            await model.refresh()
        } top: { _ in
            if !model.list.items.isEmpty { OfflineBanner(tr("games.offline.saved")) }
        } empty: {
            EmptyState(art: .games, title: tr("games.none.title"), message: tr("games.none.body")) {
                OnvoButton(tr("games.library.browse"), kind: .secondary) { app.router.open(AppLink.store(category: nil)) }
            }
        }
        .navigationTitle(tr(category.titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { GameFilterMenu(model: model, surface: .toolbar).tint(OnvoColor.text) }
        }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .task(id: isVisible) {
            guard isVisible else { return }
            await model.open()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled, NetworkStatus.shared.isOnline { await model.update() }
            }
        }
        .onChange(of: app.session.id) { Task { await model.refresh() } }
    }
}

#if DEBUG
#Preview("Genre") {
    NavigationStack {
        GenrePage(category: .puzzle, model: GameListModel(.store, base: GameQuery(category: .puzzle)) { _ in GameSamples.source() })
    }
    .gamePreviewSetting()
}
#endif
