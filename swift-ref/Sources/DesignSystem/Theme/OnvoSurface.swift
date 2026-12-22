import SwiftUI

extension View {
    /// A clean control/container surface for capsules, stat boxes, and chips.
    /// Uses a primary-tinted fill + hairline border so it reads correctly in BOTH
    /// themes — a soft light-grey on white in light mode, a gentle recessed panel
    /// (never a bright slab) in dark mode — without blending into the page.
    func onvoControlSurface<S: InsettableShape>(_ shape: S) -> some View {
        modifier(OnvoControlSurface(shape: shape))
    }
}

private struct OnvoControlSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity(0.06), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }
}
