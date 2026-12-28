import SwiftUI

extension DynamicTypeSize {
    /// Text follows the size chosen on the device up to here. Beyond it, buttons and cards
    /// would no longer hold their words.
    static let onvoLimit = DynamicTypeSize.xxxLarge
}

extension View {
    /// The direction of the app's own language, and the limit for the text size of the device.
    /// SwiftUI's environment does not reach sheets, menus and bars, so the scene is told as well.
    func appTraits(direction: LayoutDirection) -> some View {
        environment(\.layoutDirection, direction)
            .dynamicTypeSize(...DynamicTypeSize.onvoLimit)
            .background { AppTraits(direction: direction).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

private struct AppTraits: UIViewRepresentable {
    let direction: LayoutDirection

    func makeUIView(context: Context) -> Probe {
        UISearchTextField.appearance().keepsMagnifier = true
        return Probe()
    }

    func updateUIView(_ probe: Probe, context: Context) { probe.direction = direction == .rightToLeft ? .rightToLeft : .leftToRight }

    /// Tells the scene as soon as it is in one.
    final class Probe: UIView {
        var direction: UITraitEnvironmentLayoutDirection = .leftToRight { didSet { apply() } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            // The size can change while the app is open.
            NotificationCenter.default.addObserver(self, selector: #selector(limitText), name: UIContentSizeCategory.didChangeNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not made from a file.") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window.map(KeyboardTap.install)
            apply()
            limitText()
        }

        private func apply() {
            guard let scene = window?.windowScene else { return }
            // An override that was never set can not be read, so this compares with the result.
            if scene.traitCollection.layoutDirection != direction { scene.traitOverrides.layoutDirection = direction }
        }

        /// Up to the limit the scene keeps what the device says.
        @objc private func limitText() {
            guard let scene = window?.windowScene else { return }
            let limit = UIContentSizeCategory(.onvoLimit)
            if UIApplication.shared.preferredContentSizeCategory > limit {
                scene.traitOverrides.preferredContentSizeCategory = limit
            } else {
                scene.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
            }
        }
    }
}

extension UISearchTextField {
    /// The system chooses the side of the magnifier by the language of the device. When the app is in a
    /// language of the other direction, it ends on the side that is never shown. Set through the
    /// appearance, so it reaches every search field.
    @objc fileprivate dynamic var keepsMagnifier: Bool {
        get { leftView != nil }
        set {
            guard newValue else { return }
            // The field gets its picture after it has come into the window.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                font = OnvoFont.fixed(.body)
                guard leftView == nil, rightViewMode == .never, let magnifier = rightView else { return }
                rightView = nil
                leftView = magnifier
                leftViewMode = .always
            }
        }
    }
}
