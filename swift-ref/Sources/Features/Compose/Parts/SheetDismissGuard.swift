import SwiftUI
import UIKit

extension View {
    /// Keeps a sheet open while `isActive`, and tells when somebody pulled it down anyway, so
    /// that it can ask first. SwiftUI alone only refuses, without a word.
    func guardsDismissal(_ isActive: Bool, onAttempt: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(isActive)
            .background(DismissalWatcher(onAttempt: onAttempt).accessibilityHidden(true))
    }
}

private struct DismissalWatcher: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> Watcher { Watcher() }
    func updateUIViewController(_ controller: Watcher, context: Context) { controller.relay.onAttempt = onAttempt }

    final class Watcher: UIViewController {
        let relay = Relay()

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            var root: UIViewController = self
            while let parent = root.parent { root = parent }
            guard let presentation = root.presentationController, presentation.delegate !== relay else { return }
            relay.next = presentation.delegate
            presentation.delegate = relay
        }
    }

    /// Stands before SwiftUI's own delegate, which learns from it when the sheet is gone.
    final class Relay: NSObject, UIAdaptivePresentationControllerDelegate {
        var onAttempt: () -> Void = {}
        weak var next: (any UIAdaptivePresentationControllerDelegate)?

        func presentationControllerDidAttemptToDismiss(_ controller: UIPresentationController) {
            next?.presentationControllerDidAttemptToDismiss?(controller)
            onAttempt()
        }

        func presentationControllerShouldDismiss(_ controller: UIPresentationController) -> Bool {
            next?.presentationControllerShouldDismiss?(controller) ?? true
        }

        func presentationControllerWillDismiss(_ controller: UIPresentationController) {
            next?.presentationControllerWillDismiss?(controller)
        }

        func presentationControllerDidDismiss(_ controller: UIPresentationController) {
            next?.presentationControllerDidDismiss?(controller)
        }
    }
}
