import SwiftUI

/// Buttons in equal parts next to each other, or below each other as soon as one of them would cut its words. How long a
/// word is depends on the language and the text size, so the row measures instead of asking for either.
struct EvenRow: Layout {
    var spacing = OnvoSpacing.md
    /// Labels may get a little smaller before the row gives up. `OnvoButton` draws them down to 0.8.
    private let shrink = 0.86

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? widest(ideal) * CGFloat(ideal.count) + gaps(ideal.count)
        let isRow = fits(ideal, in: width)
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: isRow ? part(width, ideal.count) : width, height: nil)).height }
        return CGSize(width: width, height: isRow ? heights.max() ?? 0 : heights.reduce(0, +) + gaps(heights.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let isRow = fits(subviews.map { $0.sizeThatFits(.unspecified) }, in: bounds.width)
        var origin = bounds.origin
        for view in subviews {
            let size = ProposedViewSize(width: isRow ? part(bounds.width, subviews.count) : bounds.width, height: isRow ? bounds.height : nil)
            view.place(at: origin, anchor: .topLeading, proposal: size)
            if isRow { origin.x += (size.width ?? 0) + spacing } else { origin.y += view.sizeThatFits(size).height + spacing }
        }
    }

    private func fits(_ ideal: [CGSize], in width: CGFloat) -> Bool {
        // Rounding must not turn a row that just fits into a stack.
        widest(ideal) * shrink <= part(width, ideal.count) + 0.5
    }

    private func widest(_ sizes: [CGSize]) -> CGFloat { sizes.map(\.width).max() ?? 0 }
    private func gaps(_ count: Int) -> CGFloat { spacing * CGFloat(count - 1) }
    private func part(_ width: CGFloat, _ count: Int) -> CGFloat { (width - gaps(count)) / CGFloat(count) }
}
