import SwiftUI

/// The best rated games in pages of three, each with its place.
struct TopRatedRail: View {
    let games: [Game]
    let layout: StoreLayout
    let seeAll: () -> Void

    private struct Ranked: Identifiable {
        let rank: Int
        let game: Game
        var id: Game.ID { game.id }
    }

    private struct RankedPage: Identifiable {
        let id: Int
        let rows: [Ranked]
    }

    private var pages: [RankedPage] {
        let ranked = games.enumerated().map { Ranked(rank: $0.offset + 1, game: $0.element) }
        return stride(from: 0, to: ranked.count, by: 3).map { start in
            RankedPage(id: start, rows: Array(ranked[start..<min(start + 3, ranked.count)]))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            SectionHeader(tr("games.topRated")) {
                SectionHeaderLink(title: tr("games.seeAll"), section: tr("games.topRated"), action: seeAll)
                    .accessibilityLabel(tr("games.topRated.all"))
            }
            .padding(.horizontal, layout.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: OnvoSpacing.xl) {
                    ForEach(pages) { page in
                        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                            ForEach(page.rows) { GameRow(game: $0.game, section: "rated", rank: $0.rank) }
                        }
                        .frame(width: layout.rankedPage)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, layout.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}
