import SwiftUI

/// Shows its content through a window that moves between the whole screen and a cover.
/// The content is only transformed, never laid out again, so the game keeps its size.
struct PlayerMorphEffect: ViewModifier, Animatable {
    var progress: CGFloat
    let screen: CGSize
    let target: CGRect
    let targetRadius: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let morph = PlayerMorph(progress: progress, screen: screen, target: target, targetRadius: targetRadius)
        let frame = morph.frame
        let scale = morph.scale
        content
            .frame(width: screen.width, height: screen.height)
            // A plain rounded rectangle, because a mask would cost the running game a pass per frame.
            .frame(width: frame.width / scale, height: frame.height / scale)
            .clipShape(RoundedRectangle.onvo(morph.radius / scale))
            .scaleEffect(scale)
            .frame(width: screen.width, height: screen.height)
            .offset(x: frame.midX - screen.width / 2, y: frame.midY - screen.height / 2)
    }
}
