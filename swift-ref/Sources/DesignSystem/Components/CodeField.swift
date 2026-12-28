import SwiftUI

/// Boxes for a one-time code. One invisible text field lies over all of them (`CodeFieldInput`), so
/// the code from Messages, pasting, deleting and VoiceOver work like in any other field.
/// It opens the keyboard when it appears.
///
///     CodeField(code: $code, error: problem) { code in Task { await model.verify(code) } }
struct CodeField: View {
    @Binding private var code: String
    private let length: Int
    private let error: String?
    private let onComplete: (String) -> Void

    @State private var isFocused = false
    @State private var submitted: String?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter onComplete: runs once for every code that reaches the full length.
    init(code: Binding<String>, length: Int = 6, error: String? = nil, onComplete: @escaping (String) -> Void) {
        _code = code
        self.length = length
        self.error = error
        self.onComplete = onComplete
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            boxes
                .overlay { input }
                // Digits run left to right in Arabic too.
                .environment(\.layoutDirection, .leftToRight)
                .modifier(Shake(trigger: reduceMotion ? nil : error))
                .sensoryFeedback(trigger: error) { _, new in new == nil ? nil : .error }
            if let error { Hint(error, icon: .alert, tone: .danger).transition(.opacity) }
        }
        .opacity(isEnabled ? 1 : 0.6)
        .onvoAnimation(OnvoMotion.control, value: error)
        .onChange(of: code) { _, code in submitWhenFull(code) }
    }

    private var boxes: some View {
        let digits = Array(code)
        return HStack(spacing: OnvoSpacing.sm) {
            ForEach(0..<length, id: \.self) { index in
                CodeBox(digit: index < digits.count ? digits[index] : nil,
                        isCurrent: isFocused && index == min(digits.count, length - 1),
                        hasError: error != nil)
            }
        }
        .accessibilityHidden(true)
    }

    private var input: some View {
        CodeFieldInput(code: $code, isFocused: $isFocused, length: length,
                  label: tr("ui.code.label", ["count": length]), hint: error)
    }

    private func submitWhenFull(_ code: String) {
        guard code.count == length else {
            submitted = nil
            return
        }
        guard code != submitted else { return }
        submitted = code
        onComplete(code)
    }
}

private struct CodeBox: View {
    let digit: Character?
    let isCurrent: Bool
    let hasError: Bool

    var body: some View {
        ZStack {
            if let digit {
                Text(String(digit))
                    .onvoLabelFont(.title)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.text)
                    .minimumScaleFactor(0.5)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            } else if isCurrent {
                Caret()
            }
        }
        .frame(maxWidth: 54)
        .frame(height: 60)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
        .overlay {
            RoundedRectangle.onvo(OnvoRadius.lg).strokeBorder(outline, lineWidth: 1.5)
        }
        .onvoAnimation(OnvoMotion.control, value: digit)
        .onvoAnimation(OnvoMotion.control, value: isCurrent)
    }

    private var outline: Color {
        if hasError { return OnvoColor.danger }
        return isCurrent ? OnvoColor.ring : .clear
    }
}

private struct Caret: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let bar = Capsule().fill(OnvoColor.accent).frame(width: 2, height: 24)
        if reduceMotion {
            bar
        } else {
            bar.phaseAnimator([1.0, 0.0]) { bar, opacity in
                bar.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.2).delay(0.4) }
        }
    }
}

/// Shakes once whenever a new error arrives.
private struct Shake: ViewModifier {
    let trigger: String?

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { content, offset in
            content.offset(x: trigger == nil ? 0 : offset)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-9, duration: 0.07)
                CubicKeyframe(8, duration: 0.08)
                CubicKeyframe(-5, duration: 0.08)
                CubicKeyframe(3, duration: 0.08)
                CubicKeyframe(0, duration: 0.08)
            }
        }
    }
}
