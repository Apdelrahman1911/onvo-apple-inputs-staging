import SwiftUI

/// While somebody types: straight to a game or a person, or on to all results.
struct SearchSuggestions: View {
    let model: SearchModel

    private var taps = GameTaps()
    private var actions = PeopleActions()

    init(model: SearchModel) { self.model = model }

    var body: some View {
        // Whoever starts with an @ does not look for a game.
        let hidesGames = model.scope == .people || model.wantsPerson || model.games.shownQuery.text.isEmpty
        let games = Array((hidesGames ? [] : model.games.ranked(model.games.list.items.filter(taps.shows))).prefix(4))
        let named = model.named
        let people = Array(PeopleSearch.ranked(model.scope.isGames ? [] : model.people.results ?? [], for: model.query, viewer: actions.viewer) {
            actions.state($0) == .following
        }.filter { $0.id != named?.id }.prefix(4))
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Both keep their place while the rows below come and go.
                if model.wantsPerson {
                    handle
                    word
                } else {
                    word
                    handle
                }
                ForEach(model.continued, id: \.self) { word in SearchWordRow(word: word, icon: .clock) { model.submit(word) } }
                if named != nil || model.leadsWithPeople(people, games) {
                    rows(people)
                    rows(games)
                } else {
                    rows(games)
                    rows(people)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder
    private var handle: some View {
        if let handle = model.handle { SearchHandleRow(handle: handle, model: model) }
    }

    private var word: some View {
        SearchWordRow(word: model.query, icon: .search) { model.submit() }
            .accessibilityHint(tr("search.showAll"))
    }

    private func rows(_ games: [Game]) -> some View {
        ForEach(games) { game in
            let source = "suggestion/\(game.id)"
            Button { taps.open(game, from: source) } label: {
                SearchRowLabel {
                    CoverImage(game.cover, title: GamePageText.title(game), ratio: .square, radius: OnvoRadius.md)
                        .frame(width: OnvoSize.touch)
                        .coverSource(source, radius: OnvoRadius.md)
                } text: {
                    Text(verbatim: GamePageText.title(game)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(verbatim: "\(tr(game.category.titleKey)) · \(GamePageText.creatorName(game))")
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .buttonStyle(.pressable)
            .gameMenu(game)
        }
    }

    private func rows(_ people: [Author]) -> some View {
        ForEach(people) { SearchPersonRow(person: $0, model: model) }
    }
}
