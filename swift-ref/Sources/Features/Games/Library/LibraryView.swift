import SwiftUI

/// The member's own shelves as a page of their own.
struct LibraryView: View {
    let shelf: AppLink.LibraryShelf
    @Environment(AppModel.self) private var app

    var body: some View { LibraryPage(shelf: shelf, api: app.api) }
}

private struct LibraryPage: View {
    @State private var shelf: AppLink.LibraryShelf
    @State private var model: LibraryModel
    @State private var search: GameListModel?
    @State private var text = ""
    @State private var typing = Debouncer(delay: .milliseconds(250))
    @State private var isOnScreen = false
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    init(shelf: AppLink.LibraryShelf, api: OnvoAPI) {
        _shelf = State(initialValue: shelf)
        _model = State(initialValue: LibraryModel(api: api))
    }

    private var isVisible: Bool { isOnScreen && scenePhase == .active && app.play.stage != .fullScreen }

    private var words: String { text.trimmed(to: GameLimits.search) }

    var body: some View {
        LibraryShelves(model: model, shelf: $shelf, isVisible: isVisible && words.isEmpty)
            .accessibilityHidden(!words.isEmpty)
            .overlay {
                // Over the shelf, which keeps its place meanwhile.
                if !words.isEmpty, let search {
                    GameSearchResults(model: search) { text = "" }.savedShelf(search, isVisible: true)
                }
            }
            .modifier(ShelfField(text: $text, isShown: app.isMember))
            .onChange(of: words) { _, words in find(words) }
            .onChange(of: shelf) { search = nil }
            .navigationTitle(tr("games.section.library"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { isOnScreen = true }
            .onDisappear { isOnScreen = false }
    }

    private func find(_ words: String) {
        typing.cancel()
        guard !words.isEmpty else { return }
        let list = search ?? GameListModel(.init(shelf), api: app.api)
        search = list
        typing { await list.change { $0.text = words } }
    }
}

/// The search field of the system. A guest has no shelf to search in.
private struct ShelfField: ViewModifier {
    @Binding var text: String
    let isShown: Bool

    func body(content: Content) -> some View {
        if isShown {
            content
                .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(tr("games.search.placeholder")))
                .autocorrectionDisabled()
        } else {
            content
        }
    }
}
