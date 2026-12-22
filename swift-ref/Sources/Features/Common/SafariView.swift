import SwiftUI
import SafariServices

/// An in-app web browser (`SFSafariViewController`) presented modally. It shows
/// the page URL in its own header and a Done button, so onvo.me links open
/// inside the app instead of bouncing out to Safari.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
