import SwiftUI

/// The Games tab: the Store. Rooms and the Library are pages of their own, behind the buttons
/// in the bar.
struct GamesView: View {
    @Environment(AppModel.self) private var app

    var body: some View { GamesHome(api: app.api) }
}

private struct GamesHome: View {
    @State private var store: StoreModel
    @State private var topSignal = 0
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    init(api: OnvoAPI) { _store = State(initialValue: StoreModel(api: api)) }

    private var stack: AppRouter.Stack { router.stacks[.games]! }

    /// Nothing lies over this tab.
    private var isInFront: Bool {
        router.tab == .games && stack.path.isEmpty
            && app.play.stage != .fullScreen && scenePhase == .active
    }

    var body: some View {
        StoreView(model: store, isVisible: isInFront, topSignal: topSignal)
        .navigationTitle(tr("games.title"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { router.open(AppLink.build) } label: { Label(tr("games.empty.action"), onvo: .plus) }
                    .tint(OnvoColor.text)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { router.open(.rooms(nil)) } label: { Label(tr("games.section.rooms"), onvo: .door) }
                    .tint(OnvoColor.text)
                Button { router.open(AppLink.library(.saved)) } label: { Label(tr("games.section.library"), onvo: .bookmark) }
                    .tint(OnvoColor.text)
            }
            // Search stands alone. The two before it are places of their own.
            if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.open(.search) } label: { Label(tr("search.title"), onvo: .search) }
                    .tint(OnvoColor.text)
            }
        }
        .onChange(of: stack.retaps) { goToTop() }
        // The server counts a play when the game runs. The library reads it on its next visit.
        .onChange(of: app.play.session?.phase == .running) { _, isRunning in
            guard isRunning, app.isMember, let session = app.play.session, !session.isPreview, !session.game.isLink else { return }
            app.session.games.played(session.game.id)
        }
    }

    private func goToTop() {
        topSignal += 1
        Task { await store.refresh() }
    }
}
