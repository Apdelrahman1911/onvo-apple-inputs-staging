import SwiftUI

/// A person's story on one side of the cube: 0 in front, 1 on the right, -1 on the left.
struct StorySide: Identifiable {
    let story: Story
    let place: Double

    var id: String { story.id }
}

/// Turns a card around the middle of a cube, so that two sides always meet at their edge.
/// At 0 it faces the person, at 1 and -1 it has turned away.
struct StoryCube: ViewModifier {
    let turn: Double

    func body(content: Content) -> some View {
        content
            // The light falls on the side in front.
            .overlay {
                RoundedRectangle.onvo(OnvoRadius.card).fill(.black).opacity(min(abs(turn), 1) * 0.6).allowsHitTesting(false)
            }
            .modifier(StoryCubeTurn(turn: turn))
    }
}

private struct StoryCubeTurn: GeometryEffect {
    var turn: Double

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    /// From the eye to the front of the cube, in widths.
    private static let distance = 2.6

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard turn != 0, size.width > 0 else { return ProjectionTransform() }
        let angle = turn * .pi / 2, half = size.width / 2
        // Seen from behind there would be a mirrored card.
        guard abs(turn) <= 1, cos(angle) > 0.5 / (Self.distance + 0.5) else {
            return ProjectionTransform(CGAffineTransform(translationX: size.width * 20, y: 0))
        }
        var eye = CATransform3DIdentity
        eye.m34 = -1 / (size.width * Self.distance)
        // The eye looks at the middle of the card, and the cube turns half a width behind it.
        let steps = [
            CATransform3DMakeTranslation(-half, -size.height / 2, half),
            CATransform3DMakeRotation(angle, 0, 1, 0),
            CATransform3DMakeTranslation(0, 0, -half),
            eye,
            CATransform3DMakeTranslation(half, size.height / 2, 0),
        ]
        return ProjectionTransform(steps.reduce(CATransform3DIdentity, CATransform3DConcat))
    }
}
