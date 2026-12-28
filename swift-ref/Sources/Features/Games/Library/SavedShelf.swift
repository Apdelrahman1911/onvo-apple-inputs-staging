import SwiftUI

extension View {
    /// Keeps the shelf of saved games in step with the bookmarks everywhere else, and offers to
    /// undo a removal. Other lists ignore it.
    func savedShelf(_ model: GameListModel, isVisible: Bool) -> some View {
        modifier(SavedShelf(model: model, isVisible: isVisible))
    }
}

private struct SavedShelf: ViewModifier {
    let model: GameListModel
    let isVisible: Bool
    /// A page of a game on top says itself what happened to the bookmark.
    @State private var isOnScreen = false
    @Environment(AppModel.self) private var app
    private var taps = GameTaps()

    init(model: GameListModel, isVisible: Bool) {
        self.model = model
        self.isVisible = isVisible
    }

    func body(content: Content) -> some View {
        content
            .onAppear { isOnScreen = true }
            .onDisappear { isOnScreen = false }
            .onChange(of: app.session.games.savedChanges, initial: true) { old, new in
                let left = withOnvoAnimation { model.follow(new) }
                guard isVisible, isOnScreen, old != new, let game = left.last else { return }
                app.toasts.show(Toast(title: tr("games.unsave.done"), icon: .bookmark, style: .success,
                                      action: Toast.Action(title: tr("games.undo")) { taps.setSaved(true, game) }))
            }
            // An answer from before the removal may bring a row back.
            .onChange(of: model.list.items.map(\.id)) { _ = model.follow(app.session.games.savedChanges) }
            .onChange(of: app.session.games.storedSaves) {
                if model.misses(app.session.games.savedChanges) { Task { await model.refresh() } }
            }
    }
}
