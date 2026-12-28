import SwiftUI

/// Puts views next to each other and starts a new line when the width runs out.
/// In Arabic, SwiftUI mirrors the finished layout, so lines start on the right by themselves.
struct FlowLayout: Layout {
    var spacing: CGFloat = OnvoSpacing.sm
    var lineSpacing: CGFloat = OnvoSpacing.sm
    /// Where shorter lines go.
    var alignment: HorizontalAlignment = .leading

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        lines(for: subviews, in: proposal).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // Breaks lines by the same proposal as above. The bounds only hug the longest line, and
        // measuring wrapped text again in them could wrap it differently.
        let frames = lines(for: subviews, in: proposal).frames(in: bounds, indent: indent)
        for (view, frame) in zip(subviews, frames) { view.place(at: frame.origin, proposal: ProposedViewSize(frame.size)) }
    }

    private var indent: CGFloat {
        switch alignment {
        case .center: 0.5
        case .trailing: 1
        default: 0
        }
    }

    private func lines(for subviews: Subviews, in proposal: ProposedViewSize) -> FlowLines {
        FlowLines(count: subviews.count, width: proposal.width ?? .infinity, spacing: spacing, lineSpacing: lineSpacing) {
            subviews[$0].sizeThatFits(ProposedViewSize(width: $1, height: nil))
        }
    }
}
