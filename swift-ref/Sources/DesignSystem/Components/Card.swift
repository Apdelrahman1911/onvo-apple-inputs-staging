import SwiftUI

/// A solid surface for content that belongs together. Glass is for things that float.
struct Card<Content: View>: View {
    var padding: CGFloat = OnvoSpacing.lg
    var isRaised = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .cardSurface(isRaised: isRaised)
    }
}

extension View {
    /// The card background without padding, for covers and lists that reach the edge.
    /// - Parameter isRaised: for cards on a sheet, which is already lighter than the page.
    func cardSurface(radius: CGFloat = OnvoRadius.card, isRaised: Bool = false) -> some View {
        modifier(CardSurface(radius: radius, isRaised: isRaised))
    }
}

extension EnvironmentValues {
    /// The sheet over a running game is a blur at every height. Its cards let a little of it through.
    @Entry var isOnBlur = false
}

private struct CardSurface: ViewModifier {
    let radius: CGFloat
    let isRaised: Bool
    @Environment(\.isOnBlur) private var isOnBlur

    private var color: Color { !isRaised ? OnvoColor.card : isOnBlur ? OnvoColor.cardOnBlur : OnvoColor.cardRaised }

    func body(content: Content) -> some View {
        content.background(color, in: RoundedRectangle.onvo(radius)).onvoCorners(radius)
    }
}

/// One physical pixel, at any display scale.
struct Hairline: View {
    var axis: Axis = .horizontal
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let width = 1 / max(displayScale, 1)
        OnvoColor.hairline
            .frame(width: axis == .vertical ? width : nil, height: axis == .horizontal ? width : nil)
            .accessibilityHidden(true)
    }
}
