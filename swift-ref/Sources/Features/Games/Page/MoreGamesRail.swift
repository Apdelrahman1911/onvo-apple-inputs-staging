import SwiftUI

/// Somewhere to go on: the maker's other games, or the newest ones of the Store.
struct MoreGamesRail: View {
    let games: [Game]
    let title: String
    /// One rail inside another page can show a game that is on screen elsewhere too.
    let page: Game.ID

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(title).padding(.horizontal, OnvoSpacing.page)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: OnvoSpacing.md) {
                    ForEach(games) { game in
                        GameCard(game: game, section: "more/\(page)").frame(width: StoreLayout.smallCard)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}
