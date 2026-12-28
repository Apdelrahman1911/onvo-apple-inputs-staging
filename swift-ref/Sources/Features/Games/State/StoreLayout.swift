import Foundation

/// Measures of a page of games, from its width.
struct StoreLayout: Equatable {
    let width: CGFloat
    let margin: CGFloat
    let columns: Int
    /// Tablets and landscape phones.
    let isWide: Bool

    static let gutter: CGFloat = 12

    init(width: CGFloat, hasLargeText: Bool) {
        self.width = width
        isWide = width >= 600
        // The system's own margin, as in `OnvoSpacing.page`.
        margin = max(width >= 414 ? 20 : 16, ((width - 1080) / 2).rounded(.down))
        let content = max(width - 2 * margin, 0)
        let fitting = Int((content + Self.gutter) / ((isWide ? 210 : 160) + Self.gutter))
        columns = hasLargeText ? (isWide ? 2 : 1) : max(fitting, 2)
    }

    var content: CGFloat { max(width - 2 * margin, 0) }

    /// One card of the grid.
    var cell: CGFloat { max((content - Self.gutter * CGFloat(columns - 1)) / CGFloat(columns), 0) }

    /// The next one always shows its edge, which says that there is more.
    var hero: CGFloat { min(max(content - 16, 0), 640) }

    var rankedPage: CGFloat { min(max(content - 28, 0), 400) }

    /// A small card on a shelf. Two of them are wider than any phone, so a shelf always slides there.
    static let smallCard: CGFloat = 210

    /// More games than this and the shelf offers a page of its own.
    var shelfCount: Int { max(Int((content + Self.gutter) / (Self.smallCard + Self.gutter)), 2) }

    /// The next one shows its edge.
    var largeCard: CGFloat { min(max(content * 0.86, 0), 380) }

    var railCard: CGFloat { isWide ? 260 : min(max(content * 0.62, 0), 240) }
}
