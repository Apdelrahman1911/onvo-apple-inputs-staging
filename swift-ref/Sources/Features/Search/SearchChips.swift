import SwiftUI

/// One row for everything a search can be narrowed to: all, games, people, then the genres of games.
struct SearchChips: View {
    let model: SearchModel

    var body: some View {
        let isFiltered = model.scope.isGames && model.games.query.isFiltered
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ChipBar(selection: Binding(get: { model.scope }, set: model.choose), choices: choices, label: tr("games.filters"))
                // Play mode and order are only for games.
                if model.scope.isGames {
                    GameFilterMenu(model: model.games).padding(.trailing, OnvoSpacing.page - 2).transition(.opacity)
                }
            }
            if isFiltered { GameFilterSummary(model: model.games, margin: OnvoSpacing.page).transition(.opacity) }
        }
        .padding(.vertical, OnvoSpacing.xs)
        .readableWidth()
        .onvoAnimation(OnvoMotion.control, value: model.scope.isGames)
        .onvoAnimation(OnvoMotion.control, value: isFiltered)
    }

    private var choices: [Choice<SearchModel.Scope>] {
        [Choice(.all, tr("search.scope.all")), Choice(.games, tr("games.title")), Choice(.people, tr("search.people"))]
            + GameCategory.allCases.map { Choice(.genre($0), tr($0.titleKey)) }
    }
}

extension View {
    /// Keeps a row under the bar of the system. Both stand on the page itself, because chips can not be read
    /// over the art that scrolls by, and what scrolls fades out below them.
    func rowUnderBar(@ViewBuilder _ row: () -> some View) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            row()
                .frame(maxWidth: .infinity)
                .background { OnvoColor.canvas.ignoresSafeArea(edges: .top) }
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [OnvoColor.canvas, OnvoColor.canvas.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 12)
                        .offset(y: 12)
                        .allowsHitTesting(false)
                }
        }
    }
}
