import SwiftUI
import UIKit

extension View {
    /// Art at the top of a page grows upwards while the page is pulled down, so that no gap opens above it, and the
    /// spinner of a refresh turns in front of it. At rest its upper edge is that of the scroll view.
    func fillsPull(softens: Bool = false) -> some View { modifier(PullStretch(softens: softens)) }
}

private struct PullStretch: ViewModifier {
    /// Art gets a little out of focus on the way.
    let softens: Bool
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .visualEffect { [pull, blur = softens && !reduceMotion ? min(pull / 16, 10) : 0] content, proxy in
                content
                    .blur(radius: blur)
                    .scaleEffect(proxy.size.height > 0 ? 1 + pull / proxy.size.height : 1, anchor: .bottom)
            }
            // Beside the effect, which would move it too.
            .background { PullReader { pull = $0 }.accessibilityHidden(true) }
    }
}

/// How far the upper edge of this view lies below the edge of its scroll view. SwiftUI does not count the room
/// that a refresh holds open, so this asks the scroll view itself.
private struct PullReader: UIViewRepresentable {
    let onPull: (CGFloat) -> Void

    func makeUIView(context: Context) -> Reader { Reader() }
    func updateUIView(_ reader: Reader, context: Context) { reader.onPull = onPull }

    final class Reader: UIView {
        var onPull: ((CGFloat) -> Void)?
        private var last: CGFloat = 0
        private var watch: NSKeyValueObservation?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not made from a file.") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            watch = nil
            guard window != nil else { return }
            var view = superview
            while let next = view, !(next is UIScrollView) { view = next.superview }
            guard let scroll = view as? UIScrollView else { return }
            watch = scroll.observe(\.contentOffset) { [weak self] scroll, _ in
                MainActor.assumeIsolated { self?.measure(scroll) }
            }
        }

        private func measure(_ scroll: UIScrollView) {
            if let spinner = scroll.refreshControl, spinner.layer.zPosition == 0 {
                spinner.layer.zPosition = 1
                spinner.tintColor = .white
            }
            let pull = max(0, convert(CGPoint.zero, to: scroll).y - scroll.bounds.minY)
            guard abs(pull - last) > 0.1 else { return }
            last = pull
            // When a refresh ends, the system moves the page back in one animation of its own.
            let duration = UIView.inheritedAnimationDuration
            if duration > 0 { withAnimation(.easeInOut(duration: duration)) { onPull?(pull) } } else { onPull?(pull) }
        }
    }
}
