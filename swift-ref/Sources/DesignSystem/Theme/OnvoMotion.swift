import SwiftUI
import UIKit

/// The three springs of the app. Movement explains a change; with Reduce Motion it becomes a fade.
enum OnvoMotion {
    /// Taps, toggles and selection.
    static let control = Animation.snappy(duration: 0.28)
    /// Cards, sections and anything that changes place.
    static let layout = Animation.smooth(duration: 0.4)
    /// The small overshoot when a like or save turns on.
    static let pop = Animation.spring(response: 0.32, dampingFraction: 0.52)
    /// What replaces a spring when Reduce Motion is on.
    static let fade = Animation.easeInOut(duration: 0.2)
}

extension View {
    /// Like `animation(_:value:)`, with a fade when Reduce Motion is on.
    func onvoAnimation<Value: Equatable>(_ animation: Animation = OnvoMotion.layout, value: Value) -> some View {
        modifier(OnvoAnimationModifier(animation: animation, value: value))
    }
}

private struct OnvoAnimationModifier<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? OnvoMotion.fade : animation, value: value)
    }
}

/// Runs a change with an ONVO spring, or a fade when Reduce Motion is on.
@MainActor
func withOnvoAnimation<Result>(_ animation: Animation = OnvoMotion.layout, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(UIAccessibility.isReduceMotionEnabled ? OnvoMotion.fade : animation, body)
}

/// Touch feedback for moments that are not tied to a view's state.
/// Views that already hold the state use `sensoryFeedback(_:trigger:)`.
@MainActor
enum Haptics {
    enum Kind { case select, tap, thud, success, warning, failure }

    static func play(_ kind: Kind) {
        switch kind {
        case .select: UISelectionFeedbackGenerator().selectionChanged()
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .thud: UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .failure: UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}
