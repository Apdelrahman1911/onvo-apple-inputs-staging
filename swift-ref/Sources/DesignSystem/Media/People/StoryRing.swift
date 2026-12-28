import SwiftUI

/// The ring of a person with a story. `Avatar(…, ring:)` draws it around a face.
struct StoryRing: View {
    enum State {
        case unseen, seen
        /// The reader's own place without a story yet: no ring, and a plus to add one.
        case own
    }

    private let state: State
    private let size: CGFloat
    private let shape: AvatarShape

    init(_ state: State, size: CGFloat, shape: AvatarShape = AvatarShape()) {
        self.state = state
        self.size = size
        self.shape = shape
    }

    var body: some View {
        shape
            .strokeBorder(color, lineWidth: Self.width(for: size))
            .frame(width: size, height: size)
            .onvoAnimation(OnvoMotion.fade, value: state)
            .allowsHitTesting(false)
    }

    private var color: Color {
        switch state {
        case .unseen: OnvoColor.ring
        case .seen: OnvoColor.hairline
        case .own: .clear
        }
    }

    private static func width(for size: CGFloat) -> CGFloat { size >= 90 ? 3 : 2 }

    /// The space between the outside of the ring and the face.
    static func inset(for size: CGFloat) -> CGFloat {
        width(for: size) + max(2, (size * 0.045).rounded())
    }
}
