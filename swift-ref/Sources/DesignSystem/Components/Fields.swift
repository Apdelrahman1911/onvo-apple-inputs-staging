import SwiftUI

/// A labeled text field for forms.
///
///     OnvoTextField(tr("profile.username"), text: $name, prefix: "@", error: problem, limit: 24, isLatin: true)
///         .textContentType(.username)
///
/// Keyboard, content type, capitalization and submit label come from the usual modifiers.
struct OnvoTextField: View {
    private let label: String
    @Binding private var text: String
    private let prompt: String
    private let prefix: String?
    private let hint: String?
    private let error: String?
    private let limit: Int?
    private let isSecure: Bool
    private let isLatin: Bool

    @FocusState private var isFocused: Bool
    @State private var isRevealed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.scenePhase) private var scenePhase

    /// - Parameters:
    ///   - limit: shows a counter that turns red above it. Longer text is kept, not cut off.
    ///   - isSecure: hides the text behind dots, with a button to show it.
    ///   - isLatin: for names, addresses and passwords, which run left to right in any language.
    init(_ label: String, text: Binding<String>, prompt: String = "", prefix: String? = nil, hint: String? = nil,
         error: String? = nil, limit: Int? = nil, isSecure: Bool = false, isLatin: Bool = false) {
        self.label = label
        _text = text
        self.prompt = prompt
        self.prefix = prefix
        self.hint = hint
        self.error = error
        self.limit = limit
        self.isSecure = isSecure
        self.isLatin = isLatin
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .onvoFont(.meta, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityHidden(true)
                Spacer(minLength: OnvoSpacing.sm)
                if let limit { CharacterCount(text.count, limit: limit) }
            }
            box
            if let error {
                Hint(error, icon: .alert, tone: .danger).transition(.opacity)
            } else if let hint {
                Hint(hint).transition(.opacity)
            }
        }
        .opacity(isEnabled ? 1 : 0.42)
        // The system takes a picture of the screen for the app switcher.
        .onChange(of: scenePhase) { if scenePhase != .active { isRevealed = false } }
        .onvoAnimation(OnvoMotion.control, value: error)
        .onvoAnimation(OnvoMotion.control, value: isFocused)
    }

    private var box: some View {
        HStack(spacing: 4) {
            HStack(spacing: 1) {
                if let prefix {
                    Text(verbatim: prefix).onvoFont(.body).foregroundStyle(OnvoColor.textTertiary).accessibilityHidden(true)
                }
                input
                    .onvoFont(.body)
                    .foregroundStyle(OnvoColor.text)
                    .tint(OnvoColor.accent)
                    .focused($isFocused)
                    .accessibilityLabel(label)
                    .accessibilityHint(error ?? hint ?? "")
            }
            .modifier(LatinDirection(isOn: isLatin))
            endButton
        }
        .padding(.leading, OnvoSpacing.lg)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .overlay {
            RoundedRectangle.onvo(OnvoRadius.xl)
                .strokeBorder(outline, lineWidth: 1.5)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }

    @ViewBuilder
    private var input: some View {
        let prompt = Text(prompt).foregroundStyle(OnvoColor.textTertiary)
        if isSecure && !isRevealed {
            SecureField(label, text: $text, prompt: prompt)
        } else {
            TextField(label, text: $text, prompt: prompt)
        }
    }

    @ViewBuilder
    private var endButton: some View {
        if isSecure {
            IconButton(isRevealed ? .eyeOff : .eye, label: tr(isRevealed ? "ui.field.hide" : "ui.field.show"), size: 36) {
                let wasFocused = isFocused
                isRevealed.toggle()
                // Showing the text swaps the field for another one, which starts without focus.
                if wasFocused { Task { isFocused = true } }
            }
        } else if isFocused && !text.isEmpty {
            ClearButton { text = "" }
        } else {
            Color.clear.frame(width: 10, height: OnvoSize.touch)
        }
    }

    private var outline: Color {
        if error != nil { return OnvoColor.danger }
        return isFocused ? OnvoColor.ring : .clear
    }
}

private struct LatinDirection: ViewModifier {
    let isOn: Bool
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content.environment(\.layoutDirection, isOn ? .leftToRight : direction)
    }
}

/// The small cross inside a field.
struct ClearButton: View {
    let action: () -> Void

    var body: some View {
        IconButton(.closeCircle, label: tr("ui.field.clear"), isOn: true, tint: OnvoColor.textTertiary, size: 32, action: action)
            .accessibilityRemoveTraits(.isSelected)
    }
}

/// "12/80", red above the limit.
struct CharacterCount: View {
    private let count: Int
    private let limit: Int

    init(_ count: Int, limit: Int) {
        self.count = count
        self.limit = limit
    }

    var body: some View {
        Text(verbatim: "\u{2066}\(count)/\(limit)\u{2069}")
            .onvoFont(.caption)
            .monospacedDigit()
            .foregroundStyle(count > limit ? OnvoColor.danger : OnvoColor.textTertiary)
            .accessibilityLabel(tr("ui.field.count", ["used": count, "total": limit]))
    }
}
