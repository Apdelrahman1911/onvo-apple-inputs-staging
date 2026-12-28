import SwiftUI
import UIKit

/// The invisible text field over the boxes of `CodeField`.
///
/// It is a `UITextField` because the caret has to stay behind the last digit. Nobody can see
/// it, and a tap on the first box would otherwise make delete do nothing.
struct CodeFieldInput: UIViewRepresentable {
    @Binding var code: String
    /// Follows the keyboard. The field asks for it by itself when it appears.
    @Binding var isFocused: Bool
    let length: Int
    let label: String
    let hint: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = CodeTextField()
        field.keyboardType = .numberPad
        field.textContentType = .oneTimeCode
        field.textColor = .clear
        field.tintColor = .clear
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.input = self
        context.coordinator.isEnabled = context.environment.isEnabled
        if field.text != code { field.text = code }
        field.accessibilityLabel = label
        field.accessibilityHint = hint
    }

    /// Covers the boxes completely, so a tap or a long press works on each of them.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        fileprivate var input: CodeFieldInput
        /// While a code is being checked nothing can be typed, but the keyboard stays open.
        fileprivate var isEnabled = true

        fileprivate init(_ input: CodeFieldInput) { self.input = input }

        @objc func textChanged(_ field: UITextField) {
            let typed = field.text ?? ""
            let clean = TypedText.digits(in: typed, limit: input.length)
            if clean != typed { field.text = clean }
            if clean != input.code { input.code = clean }
        }

        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                       replacementString string: String) -> Bool { isEnabled }

        func textFieldDidBeginEditing(_ textField: UITextField) { input.isFocused = true }
        func textFieldDidEndEditing(_ textField: UITextField) { input.isFocused = false }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            let end = textField.endOfDocument
            guard let selection = textField.selectedTextRange,
                  textField.offset(from: selection.start, to: end) != 0 else { return }
            textField.selectedTextRange = textField.textRange(from: end, to: end)
        }
    }
}

private final class CodeTextField: UITextField {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // After the current view update, because focus changes the state of the boxes.
        Task { [weak self] in _ = self?.becomeFirstResponder() }
    }

    /// Selecting and copying make no sense for text that nobody can see.
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(UIResponderStandardEditActions.paste(_:)) && super.canPerformAction(action, withSender: sender)
    }
}
