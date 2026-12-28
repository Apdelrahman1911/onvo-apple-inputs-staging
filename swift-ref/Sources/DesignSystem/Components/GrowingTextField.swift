import SwiftUI

/// A text field that grows with its content and then scrolls, for messages and comments.
/// It has no surface of its own: the composer around it brings one.
///
///     GrowingTextField(text: $draft, prompt: tr("chat.placeholder"))
///     GrowingTextField(text: $reply, prompt: …, returnKey: .send { send() })
struct GrowingTextField: View {
    enum ReturnKey {
        case newLine
        /// The return key sends instead of starting a new line.
        case send(() -> Void)
    }

    @Binding private var text: String
    private let prompt: String
    private let lines: ClosedRange<Int>
    private let returnKey: ReturnKey

    init(text: Binding<String>, prompt: String, lines: ClosedRange<Int> = 1...6, returnKey: ReturnKey = .newLine) {
        _text = text
        self.prompt = prompt
        self.lines = lines
        self.returnKey = returnKey
    }

    var body: some View {
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(OnvoColor.textTertiary), axis: .vertical)
            .lineLimit(lines)
            .onvoLabelFont(.body)
            .foregroundStyle(OnvoColor.text)
            .tint(OnvoColor.accent)
            .submitLabel(submitLabel)
            .onChange(of: text, sendOnReturn)
    }

    private var submitLabel: SubmitLabel {
        if case .send = returnKey { return .send }
        return .return
    }

    /// A field with several lines never calls `onSubmit`. Its return key types a line break,
    /// so that is what is caught here. Pasted text may contain line breaks and stays as it is.
    private func sendOnReturn(_ old: String, _ new: String) {
        guard case .send(let send) = returnKey, let before = TypedText.beforeReturn(old: old, new: new) else { return }
        text = before
        if !before.allSatisfy(\.isWhitespace) { send() }
    }
}
