import SwiftUI
import UIKit
import WebKit

/// A tap next to a field puts the keyboard away, on every page and sheet of the window. Whatever
/// was tapped still gets its touch.
@MainActor
final class KeyboardTap: NSObject, UIGestureRecognizerDelegate {
    private static let shared = KeyboardTap()
    fileprivate static let kept = NSHashTable<UIView>.weakObjects()
    /// Not whether the keyboard is on screen: with one on the desk, the field still has to be left.
    private var isWriting = false

    static func install(in window: UIWindow) {
        guard window.gestureRecognizers?.contains(where: { $0.delegate === shared }) != true else { return }
        let tap = UITapGestureRecognizer(target: shared, action: #selector(putAway))
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        tap.delegate = shared
        window.addGestureRecognizer(tap)
    }

    private override init() {
        super.init()
        let center = NotificationCenter.default
        for name in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
            center.addObserver(self, selector: #selector(begun), name: name, object: nil)
        }
        for name in [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification] {
            center.addObserver(self, selector: #selector(ended), name: name, object: nil)
        }
    }

    @objc private func begun() { isWriting = true }
    @objc private func ended() { isWriting = false }
    @objc private func putAway(_ tap: UITapGestureRecognizer) { tap.view?.endEditing(true) }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard isWriting else { return false }
        // Fields move the cursor themselves, and a game on a page has fields of its own.
        var view = touch.view
        while let next = view {
            if next is any UITextInput || next is WKWebView { return false }
            view = next.superview
        }
        return !Self.kept.allObjects.contains { $0.window === touch.window && $0.bounds.contains(touch.location(in: $0)) }
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

extension View {
    /// The keyboard stays when somebody taps here: on a composer with its buttons and suggestions.
    func keepsKeyboard() -> some View { background { KeyboardArea().accessibilityHidden(true) } }
}

private struct KeyboardArea: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        KeyboardTap.kept.add(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
