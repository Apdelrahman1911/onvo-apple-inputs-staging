import SwiftUI

/// Finds games and people. The field and its Cancel button are the system's.
struct SearchView: View {
    @Environment(AppModel.self) private var app

    var body: some View { SearchPage(api: app.api, account: app.status?.user.id) }
}

private struct SearchPage: View {
    @State private var model: SearchModel
    @State private var isSearching = false
    @Environment(AppModel.self) private var app
    @Environment(Relationships.self) private var relationships

    init(api: OnvoAPI, account: String?) { _model = State(initialValue: SearchModel(api: api, account: account)) }

    var body: some View {
        content
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationTitle(tr("search.title"))
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $model.text, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text(tr("search.prompt")))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit(of: .search) {
                // An @ with the whole username says where to go.
                if model.wantsPerson, let person = model.named { app.router.open(person, from: model) } else { model.submit() }
            }
            .onChange(of: model.text) { model.typed() }
            .onChange(of: model.games.query.category) { model.genreChanged() }
            .task {
                async let blocked: Void = app.isMember ? relationships.loadBlocked() : ()
                async let games: Void = app.isMember ? app.session.games.loadBlocked() : ()
                await model.open()
                _ = await (blocked, games)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.stage {
        case .start: SearchStart(model: model)
        case .typing:
            // What narrows it down comes with the results, unless something is chosen already.
            SearchSuggestions(model: model).rowUnderBar { if model.scope != .all { SearchChips(model: model) } }
        case .results: results.rowUnderBar { SearchChips(model: model) }
        }
    }

    @ViewBuilder
    private var results: some View {
        switch model.scope {
        case .all: SearchResults(model: model)
        case .games, .genre: GameSearchResults(model: model.games, showsFilters: false) { model.text = "" }
        case .people: SearchPeople(model: model)
        }
    }
}

#if DEBUG
#Preview("Search") {
    NavigationStack { SearchView().onvoDestinations() }.previewsApp()
}
#endif
