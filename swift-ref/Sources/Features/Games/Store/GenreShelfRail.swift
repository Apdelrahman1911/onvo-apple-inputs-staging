import SwiftUI

/// The shelves of the Store, one for each genre.
struct GenreShelfList: View {
    let shelves: [GenreShelf]
    let layout: StoreLayout

    var body: some View {
        LazyVStack(alignment: .leading, spacing: OnvoSpacing.shelf) {
            ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                // One large shelf, two small ones: the page has a rhythm without a style for each genre.
                GenreShelfRail(shelf: shelf, layout: layout, isLarge: index % 3 == 0)
            }
        }
    }
}

/// The games of one genre, side by side. The next one always shows its edge.
private struct GenreShelfRail: View {
    let shelf: GenreShelf
    let layout: StoreLayout
    let isLarge: Bool
    @Environment(AppRouter.self) private var router

    private var section: String { "shelf-\(shelf.id)" }
    private var title: String { tr(shelf.category?.shelfKey ?? "games.more") }
    private var size: GameCard.Size { isLarge && shelf.items.count > layout.shelfCount ? .large : .small }
    private var width: CGFloat { size == .large ? layout.largeCard : StoreLayout.smallCard }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header.padding(.horizontal, layout.margin)
            if shelf.items.count == 1 {
                GameCard(game: shelf.items[0], section: section, size: .large)
                    .frame(maxWidth: 480)
                    .padding(.horizontal, layout.margin)
            } else {
                rail
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .prefetchImages(shelf.items.prefix(4).map(\.cover), size: CGSize(width: width, height: width / size.aspect))
    }

    @ViewBuilder
    private var header: some View {
        if let category = shelf.category, shelf.total > layout.shelfCount {
            SectionHeader(title, actionTitle: tr("games.seeAll")) { router.open(.genre(category)) }
        } else {
            SectionHeader(title)
        }
    }

    private var rail: some View {
        GameCardShape(size: size)
            .frame(width: width)
            .frame(maxWidth: .infinity)
            .overlay {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: StoreLayout.gutter) {
                        ForEach(shelf.items) { GameCard(game: $0, section: section, size: size).frame(width: width) }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, layout.margin, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
            }
    }
}

/// Two shelves on their way.
struct SkeletonGenreShelves: View {
    let layout: StoreLayout

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.shelf) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                    SkeletonLine(width: 150, height: 18)
                    GameCardShape()
                        .frame(width: StoreLayout.smallCard)
                        .overlay(alignment: .topLeading) {
                            HStack(spacing: StoreLayout.gutter) {
                                ForEach(0..<layout.shelfCount + 1, id: \.self) { _ in SkeletonGameCard().frame(width: StoreLayout.smallCard) }
                            }
                            .fixedSize()
                        }
                }
            }
        }
        .padding(.horizontal, layout.margin)
        .skeleton()
    }
}
