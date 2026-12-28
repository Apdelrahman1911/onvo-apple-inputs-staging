import SwiftUI

/// Sections one below the other. One that has nothing to show takes no gap either, though it
/// may stay in place to ask for news.
struct ShelfStack: Layout {
    var spacing: CGFloat = OnvoSpacing.shelf

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let heights = sizes.map(\.height).filter { $0 > 0 }
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                      height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let place = ProposedViewSize(width: bounds.width, height: nil)
            let height = subview.sizeThatFits(place).height
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: place)
            if height > 0 { y += height + spacing }
        }
    }
}
