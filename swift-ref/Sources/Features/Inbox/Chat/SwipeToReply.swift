import SwiftUI
import UIKit

extension View {
    /// Pulling a message toward the end of the line answers it.
    func swipeToReply(isEnabled: Bool, action: @escaping () -> Void) -> some View {
        modifier(SwipeToReply(isEnabled: isEnabled, action: action))
    }
}

/// When a pull counts, apart from any view.
enum ReplyPull {
    static let distance: CGFloat = 58
    /// More than this up or down, and the reader meant to scroll.
    static let slack: CGFloat = 30
    /// The strip at the edge of the screen belongs to the way back.
    static let edge: CGFloat = 28

    /// The message follows the finger and holds back once the pull counts.
    static func offset(_ pull: CGFloat) -> CGFloat {
        let pull = max(0, pull)
        return min(pull, distance) + max(0, pull - distance) * 0.2
    }
}

private struct SwipeToReply: ViewModifier {
    @Environment(\.chatLook) private var look
    let isEnabled: Bool
    let action: () -> Void
    @State private var pull: CGFloat = 0
    @Environment(\.layoutDirection) private var direction

    private var isReady: Bool { pull >= ReplyPull.distance }
    private var side: CGFloat { direction == .rightToLeft ? -1 : 1 }

    func body(content: Content) -> some View {
        content
            .offset(x: ReplyPull.offset(pull) * side)
            .background(alignment: .leading) {
                if pull > 0 {
                    Icon(.reply, filled: isReady, size: 20)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(isReady ? look.onMine : OnvoColor.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(isReady ? look.mine[look.mine.count - 1] : OnvoColor.fill, in: Circle())
                        .opacity(min(1, pull / ReplyPull.distance))
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: isReady) { if isReady { Haptics.play(.select) } }
            .modifier(ReplyGesture(isEnabled: isEnabled, side: side, moved: { pull = $0 }, ended: ended))
    }

    private func ended(_ isDone: Bool) {
        let counts = isDone && isReady
        withOnvoAnimation(OnvoMotion.control) { pull = 0 }
        if counts { action() }
    }
}

private struct ReplyGesture: ViewModifier {
    let isEnabled: Bool
    let side: CGFloat
    let moved: (CGFloat) -> Void
    let ended: (Bool) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if #available(iOS 18.0, *) {
            content.gesture(ReplyPan(side: side, moved: moved, ended: ended))
        } else {
            content.modifier(ReplyDrag(side: side, moved: moved, ended: ended))
        }
    }
}

/// A pan that only begins sideways. A SwiftUI drag would hold up scrolling here.
@available(iOS 18.0, *)
private struct ReplyPan: UIGestureRecognizerRepresentable {
    let side: CGFloat
    let moved: (CGFloat) -> Void
    let ended: (Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.side = side
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { context.coordinator.side = side }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let way = pan.translation(in: pan.view)
        switch pan.state {
        case .began, .changed:
            if abs(way.y) < ReplyPull.slack { moved(way.x * side) } else {
                // Switching it off ends the touch.
                pan.isEnabled = false
                pan.isEnabled = true
            }
        case .ended: ended(true)
        case .cancelled, .failed: ended(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var side: CGFloat = 1

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer, let view = pan.view, let window = view.window else { return false }
            let speed = pan.velocity(in: view)
            let x = pan.location(in: window).x
            let fromEdge = side > 0 ? x : window.bounds.width - x
            return speed.x * side > abs(speed.y) * 1.4 && fromEdge > ReplyPull.edge
        }

        /// Since iOS 26 a swipe anywhere leads back. On a message it answers instead, except at the edge.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && !(other is UIScreenEdgePanGestureRecognizer) && !(other.view is UIScrollView)
        }
    }
}

/// The same for iOS 17. Its drags run next to scrolling, so the direction is decided once.
private struct ReplyDrag: ViewModifier {
    let side: CGFloat
    let moved: (CGFloat) -> Void
    let ended: (Bool) -> Void
    @State private var isPulling: Bool?
    @GestureState private var isActive = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .global)
                    .updating($isActive) { _, active, _ in active = true }
                    .onChanged { drag in
                        let way = drag.translation
                        if isPulling == nil {
                            let fromEdge = side > 0 ? drag.startLocation.x : windowWidth - drag.startLocation.x
                            isPulling = way.width * side > abs(way.height) * 1.4 && fromEdge > ReplyPull.edge
                        }
                        guard isPulling == true else { return }
                        if abs(way.height) < ReplyPull.slack { moved(way.width * side) } else {
                            isPulling = false
                            ended(false)
                        }
                    }
                    .onEnded { _ in
                        if isPulling == true { ended(true) }
                        isPulling = nil
                    }
            )
            // The system can take the touch away without an end.
            .onChange(of: isActive) {
                guard !isActive, isPulling != nil else { return }
                if isPulling == true { ended(false) }
                isPulling = nil
            }
    }

    /// Global places count from the window, which can be narrower than the screen on an iPad.
    private var windowWidth: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState != .unattached }
        return scene?.windows.first { $0.isKeyWindow }?.bounds.width ?? UIScreen.main.bounds.width
    }
}
