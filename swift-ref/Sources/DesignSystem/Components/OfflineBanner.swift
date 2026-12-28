import Network
import Observation
import SwiftUI

/// Whether the phone has any network at all. It says nothing about ONVO's servers.
@MainActor @Observable
final class NetworkStatus {
    static let shared = NetworkStatus()

    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor in
                guard let self, self.isOnline != isOnline else { return }
                // The notes that come and go with it are on many pages.
                withOnvoAnimation { self.isOnline = isOnline }
            }
        }
        monitor.start(queue: DispatchQueue(label: "me.onvo.app.network-status"))
    }
}

/// A thin note at the top of a page that is showing saved content. It appears and goes
/// away with the connection and takes no room while the phone is online.
struct OfflineBanner: View {
    private let text: String?

    /// - Parameter text: what the page is showing, such as "Showing saved posts."
    init(_ text: String? = nil) { self.text = text }

    var body: some View {
        // Nothing around it: an empty container would still cost the page the gap of a row.
        if !NetworkStatus.shared.isOnline {
            OfflineNote(text: text ?? tr("ui.offline.banner")).transition(.opacity)
        }
    }
}

/// The look of `OfflineBanner`, without the condition.
struct OfflineNote: View {
    let text: String

    var body: some View {
        HStack(spacing: OnvoSpacing.sm) {
            Icon(.offline, size: 18)
            Text(text).onvoFont(.meta).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(OnvoColor.textSecondary)
        .padding(.horizontal, 14)
        .padding(.vertical, OnvoSpacing.sm)
        .frame(maxWidth: .infinity)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}
